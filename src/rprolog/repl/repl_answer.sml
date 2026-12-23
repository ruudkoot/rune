(* Interactive answer rendering, cyclic factoring, residual goal projection,
   WFS residual program display, `$Var` binding reuse, and single-key action
   loop for the rprolog REPL (docs/plans/language/prolog-repl.md, M3 and M4). *)
structure ReplAnswer =
struct
  structure W = Wam
  structure WI = WamInterp

  datatype answer_mode =
      ModePrompt
    | ModeAll
    | ModeCount of int

  fun defaultShowChoicepoints (sess : ReplSession.session) : unit =
    case WI.activeChoicepoints (#vm sess) of
      [] => ReplFront.out (ReplFront.paint "repl.ui" "% No active choicepoints" ^ "\n")
    | cps =>
        (ReplFront.out (ReplFront.paint "repl.ui" "% Active choicepoints:" ^ "\n");
         List.app (fn (cid, pi) =>
           ReplFront.out ("  [" ^ Int.toString cid ^ "] " ^ W.piToString pi ^ "\n")) cps)

  (* Wired to `ReplDebug.showChoicepoints` by `ReplLoop` once `ReplDebug` is loaded. *)
  val showChoicepointsHook : (ReplSession.session -> unit) ref = ref defaultShowChoicepoints

  (* ---- Flag readers ---- *)

  fun flagBool (sess : ReplSession.session, name : string, default : bool) : bool =
    case ReplSession.getFlag (sess, name) of
      SOME (PlTerm.Atom aid) =>
        let val s = PlTerm.atomName (PlTerm.atoms (WI.state (#vm sess)), aid) in
          if s = "true" orelse s = "on" then true
          else if s = "false" orelse s = "off" then false
          else default
        end
    | _ => default

  type render_opts = {
    quoted : bool,
    portray : bool,
    ignoreOps : bool,
    numbervars : bool,
    maxDepth : int option
  }

  fun compoundParts (st : PlTerm.state, t : PlTerm.term) : (string * PlTerm.term list) option =
    case PlTerm.deref t of
      PlTerm.Str1 (fid, a1) =>
        let val (aid, _) = PlTerm.functorInfo (PlTerm.functors st, fid) in
          SOME (PlTerm.atomName (PlTerm.atoms st, aid), [a1])
        end
    | PlTerm.Str2 (fid, a1, a2) =>
        let val (aid, _) = PlTerm.functorInfo (PlTerm.functors st, fid) in
          SOME (PlTerm.atomName (PlTerm.atoms st, aid), [a1, a2])
        end
    | PlTerm.Str3 (fid, a1, a2, a3) =>
        let val (aid, _) = PlTerm.functorInfo (PlTerm.functors st, fid) in
          SOME (PlTerm.atomName (PlTerm.atoms st, aid), [a1, a2, a3])
        end
    | PlTerm.Str (fid, args) =>
        let val (aid, _) = PlTerm.functorInfo (PlTerm.functors st, fid) in
          SOME (PlTerm.atomName (PlTerm.atoms st, aid), Vector.foldr op :: [] args)
        end
    | _ => NONE

  fun termListToSml (t : PlTerm.term) : PlTerm.term list =
    let
      fun go (cur, acc) =
        case PlTerm.deref cur of
          PlTerm.Atom aid => if aid = PlTerm.atomNil then List.rev acc else List.rev acc
        | PlTerm.List (h, tl) => go (tl, h :: acc)
        | _ => List.rev acc
    in
      go (t, [])
    end

  fun readAnswerWriteOpts (sess : ReplSession.session) : render_opts =
    let
      val st = WI.state (#vm sess)
      val base : render_opts = {
        quoted = true,
        portray = true,
        ignoreOps = false,
        numbervars = true,
        maxDepth = SOME 10
      }
      fun parseBool (t, d) =
        case PlTerm.deref t of
          PlTerm.Atom aid =>
            (case PlTerm.atomName (PlTerm.atoms st, aid) of
               "true" => true
             | "false" => false
             | _ => d)
        | _ => d
      fun step (item, acc : render_opts) : render_opts =
        case compoundParts (st, item) of
          SOME ("quoted", [a]) =>
            {quoted = parseBool (a, #quoted acc), portray = #portray acc,
             ignoreOps = #ignoreOps acc, numbervars = #numbervars acc, maxDepth = #maxDepth acc}
        | SOME ("portray", [a]) =>
            {quoted = #quoted acc, portray = parseBool (a, #portray acc),
             ignoreOps = #ignoreOps acc, numbervars = #numbervars acc, maxDepth = #maxDepth acc}
        | SOME ("ignore_ops", [a]) =>
            {quoted = #quoted acc, portray = #portray acc,
             ignoreOps = parseBool (a, #ignoreOps acc), numbervars = #numbervars acc, maxDepth = #maxDepth acc}
        | SOME ("numbervars", [a]) =>
            {quoted = #quoted acc, portray = #portray acc,
             ignoreOps = #ignoreOps acc, numbervars = parseBool (a, #numbervars acc), maxDepth = #maxDepth acc}
        | SOME ("max_depth", [a]) =>
            (case PlTerm.toIntInf (PlTerm.deref a) of
               SOME z =>
                 let val d = IntInf.toInt z handle Overflow => 0 in
                   {quoted = #quoted acc, portray = #portray acc,
                    ignoreOps = #ignoreOps acc, numbervars = #numbervars acc,
                    maxDepth = if d <= 0 then NONE else SOME d}
                 end
             | NONE => acc)
        | _ => acc
    in
      case ReplSession.getFlag (sess, "answer_write_options") of
        NONE => base
      | SOME optList => List.foldl step base (termListToSml optList)
    end

  (* ---- `$Var` top-level binding substitution ---- *)

  fun substituteTopVars (sess : ReplSession.session, ast : PlAst.term) : PlAst.term =
    if not (flagBool (sess, "toplevel_bindings", true)) then ast
    else
      let
        val st = WI.state (#vm sess)
        val wopts : PlIo.write_opts = {
          quoted = false,
          ignoreOps = false,
          numbervars = false,
          maxDepth = NONE,
          variableNames = [],
          opTable = !(#opTable sess)
        }
        fun walk t =
          case t of
            PlAst.Compound ("$", [PlAst.Var (nm, _)], _) =>
              (case ReplSession.lookupVarBinding (sess, nm) of
                 SOME v => PlIo.termToAst (st, v, wopts)
               | NONE => t)
          | PlAst.Compound ("$", [PlAst.Atom (nm, _)], _) =>
              (case ReplSession.lookupVarBinding (sess, nm) of
                 SOME v => PlIo.termToAst (st, v, wopts)
               | NONE => t)
          | PlAst.Compound (f, args, sp) => PlAst.Compound (f, List.map walk args, sp)
          | PlAst.Dict (tg, kvs, sp) =>
              PlAst.Dict (walk tg, List.map (fn (k, v) => (k, walk v)) kvs, sp)
          | other => other
      in
        walk ast
      end

  (* ---- Cycle-safe & factorized term formatting ---- *)

  fun derefLastVar (t : PlTerm.term) : PlTerm.term =
    case t of
      PlTerm.Var cell =>
        (case !cell of
           PlTerm.Bound (v as PlTerm.Var _) => derefLastVar v
         | _ => t)
    | _ => t

  (* Discover all cycle-root `binding ref` cells reachable from `roots` (`B53`). *)
  fun findCycleCells (roots : PlTerm.term list) : PlTerm.binding ref list =
    let
      val foundRev : PlTerm.binding ref list ref = ref []
      val saved : (PlTerm.binding ref * PlTerm.binding) list ref = ref []
      val markGen = ~999999
      val markOnStack = ~1001
      val markVisited = ~1002
      val markFound = ~1003
      fun restore () = List.app (fn (c, b) => c := b) (!saved)
      fun dfs (t : PlTerm.term) : unit =
        case derefLastVar t of
          PlTerm.Var cell =>
            (case !cell of
               PlTerm.Unbound (m, g, _) =>
                 if g = markGen then
                   if m = markOnStack then
                     (cell := PlTerm.Unbound (markFound, markGen, PlTerm.AttrNil);
                      foundRev := cell :: !foundRev)
                   else ()
                 else ()
             | oldB as PlTerm.Bound inner =>
                 (saved := (cell, oldB) :: !saved;
                  cell := PlTerm.Unbound (markOnStack, markGen, PlTerm.AttrNil);
                  dfs inner;
                  (case !cell of
                     PlTerm.Unbound (m, g, _) =>
                       if g = markGen andalso m = markFound then ()
                       else cell := PlTerm.Unbound (markVisited, markGen, PlTerm.AttrNil)
                   | _ => cell := PlTerm.Unbound (markVisited, markGen, PlTerm.AttrNil))))
        | PlTerm.List (h, tl) => (dfs h; dfs tl)
        | PlTerm.Str1 (_, a1) => dfs a1
        | PlTerm.Str2 (_, a1, a2) => (dfs a1; dfs a2)
        | PlTerm.Str3 (_, a1, a2, a3) => (dfs a1; dfs a2; dfs a3)
        | PlTerm.Str (_, args) => Vector.app dfs args
        | PlTerm.Dict (tg, kvsRef) =>
            (dfs tg;
             Vector.app (fn (_, v) => dfs v) (!kvsRef))
        | _ => ()
    in
      (List.app dfs roots before restore ())
      handle e => (restore (); raise e);
      List.rev (!foundRev)
    end

  (* Also find shared (DAG) bound variable cells when `toplevel_print_factorized = true` (`B53`). *)
  fun findSharedCells (roots : PlTerm.term list) : PlTerm.binding ref list =
    let
      val sharedRev : PlTerm.binding ref list ref = ref []
      val saved : (PlTerm.binding ref * PlTerm.binding) list ref = ref []
      val markGen = ~999999
      val markOnStack = ~1001
      val markSeenCompound = ~1002
      val markShared = ~1003
      val markSeenAtom = ~1004
      fun restore () = List.app (fn (c, b) => c := b) (!saved)
      fun isCompound t =
        case PlTerm.deref t of
          PlTerm.List _ => true
        | PlTerm.Str1 _ => true
        | PlTerm.Str2 _ => true
        | PlTerm.Str3 _ => true
        | PlTerm.Str _ => true
        | PlTerm.Dict _ => true
        | _ => false
      fun dfs (t : PlTerm.term) : unit =
        case derefLastVar t of
          PlTerm.Var cell =>
            (case !cell of
               PlTerm.Unbound (m, g, _) =>
                 if g = markGen then
                   if m = markSeenCompound then
                     (cell := PlTerm.Unbound (markShared, markGen, PlTerm.AttrNil);
                      sharedRev := cell :: !sharedRev)
                   else ()
                 else ()
             | oldB as PlTerm.Bound inner =>
                 let val comp = isCompound inner in
                   saved := (cell, oldB) :: !saved;
                   cell := PlTerm.Unbound (markOnStack, markGen, PlTerm.AttrNil);
                   dfs inner;
                   (case !cell of
                      PlTerm.Unbound (m, g, _) =>
                        if g = markGen andalso m = markShared then ()
                        else cell := PlTerm.Unbound (if comp then markSeenCompound else markSeenAtom, markGen, PlTerm.AttrNil)
                    | _ => cell := PlTerm.Unbound (if comp then markSeenCompound else markSeenAtom, markGen, PlTerm.AttrNil))
                 end)
        | PlTerm.List (h, tl) => (dfs h; dfs tl)
        | PlTerm.Str1 (_, a1) => dfs a1
        | PlTerm.Str2 (_, a1, a2) => (dfs a1; dfs a2)
        | PlTerm.Str3 (_, a1, a2, a3) => (dfs a1; dfs a2; dfs a3)
        | PlTerm.Str (_, args) => Vector.app dfs args
        | PlTerm.Dict (tg, kvsRef) =>
            (dfs tg;
             Vector.app (fn (_, v) => dfs v) (!kvsRef))
        | _ => ()
    in
      (List.app dfs roots before restore ())
      handle e => (restore (); raise e);
      List.rev (!sharedRev)
    end

  fun numbervarName (n : IntInf.int) : string =
    let
      val z26 = IntInf.fromInt 26
      val q = IntInf.div (n, z26)
      val r = IntInf.toInt (IntInf.mod (n, z26))
      val ch = String.str (Char.chr (Char.ord #"A" + r))
    in
      if q = IntInf.fromInt 0 then ch
      else ch ^ IntInf.toString q
    end

  (* Convert a term to `PlAst.term`, honoring cycle-root names (expanding `expandRootOpt`
     once at depth 0, replacing cycle/factorized cells at depth > 0 with their variable names). *)
  fun termToAstFactored
      (st : PlTerm.state, root : PlTerm.term, ropts : render_opts,
       varNameMap : (PlTerm.binding ref * string) list,
       cycleNameMap : (PlTerm.binding ref * string) list,
       expandRootCell : PlTerm.binding ref option) : PlAst.term =
    let
      val ns = PlSource.noSpan
      val effMaxDepth =
        case #maxDepth ropts of
          SOME d => if d <= 0 then NONE else SOME d
        | NONE => NONE
      fun depthHit d =
        case effMaxDepth of
          NONE => false
        | SOME lim => d >= lim
      fun lookupCell (c, ls) =
        case ls of
          [] => NONE
        | (k, v) :: rest => if k = c then SOME v else lookupCell (c, rest)
      fun atomStr aid =
        PlTerm.atomName (PlTerm.atoms st, aid)
        handle Subscript => "<atom#" ^ Int.toString aid ^ ">"
      fun functorName fid =
        let val (aid, _) = PlTerm.functorInfo (PlTerm.functors st, fid) in
          atomStr aid
        end
        handle Subscript => "<functor#" ^ Int.toString fid ^ ">"
      fun checkNumVar (nm, args) =
        if #numbervars ropts andalso nm = "$VAR" then
          case args of
            [a] =>
              (case PlTerm.toIntInf (PlTerm.deref a) of
                 SOME z =>
                   if IntInf.>= (z, IntInf.fromInt 0) then SOME (PlAst.Var (numbervarName z, ns))
                   else NONE
               | NONE => NONE)
          | _ => NONE
        else NONE

      val activeStack : PlTerm.binding ref list ref = ref []
      fun inActive c = List.exists (fn x => x = c) (!activeStack)

      fun go (depth : int) (t : PlTerm.term) : PlAst.term =
        case derefLastVar t of
          PlTerm.Var cell =>
            (case !cell of
               PlTerm.Unbound (vid, _, _) =>
                 (case lookupCell (cell, varNameMap) of
                    SOME nm => PlAst.Var (nm, ns)
                  | NONE => PlAst.Var ("_" ^ Int.toString vid, ns))
             | PlTerm.Bound inner =>
                 let
                   val isRootExpand =
                     depth = 0 andalso
                     (case expandRootCell of SOME rc => rc = cell | NONE => false)
                 in
                   if not isRootExpand then
                     case lookupCell (cell, cycleNameMap) of
                       SOME cname => PlAst.Var (cname, ns)
                     | NONE =>
                         if inActive cell then PlAst.Atom ("...", ns)
                         else
                           let
                             val prev = !activeStack
                             val () = activeStack := cell :: prev
                             val res = go depth inner
                             val () = activeStack := prev
                           in
                             res
                           end
                   else
                     let
                       val prev = !activeStack
                       val () = activeStack := cell :: prev
                       val res = go depth inner
                       val () = activeStack := prev
                     in
                       res
                     end
                 end)
        | PlTerm.Atom aid => PlAst.Atom (atomStr aid, ns)
        | PlTerm.Fix n => PlAst.Int (IntInf.fromInt n, ns)
        | PlTerm.Int z => PlAst.Int (z, ns)
        | PlTerm.Float r => PlAst.Float (r, ns)
        | PlTerm.Rat (p, q) => PlAst.Rat ((p, q), ns)
        | PlTerm.String s => PlAst.String (s, ns)
        | PlTerm.Blob (k, h) =>
            let
              val label =
                if k = PlTerm.blobStream then "<stream>(" ^ Int.toString h ^ ")"
                else "<blob:" ^ Int.toString k ^ ":" ^ Int.toString h ^ ">"
            in
              PlAst.Atom (label, ns)
            end
        | PlTerm.List (h, tl) =>
            if depthHit depth then PlAst.Atom ("...", ns)
            else PlAst.Compound (".", [go (depth + 1) h, go (depth + 1) tl], ns)
        | PlTerm.Str1 (fid, a1) =>
            let val nm = functorName fid in
              case checkNumVar (nm, [a1]) of
                SOME v => v
              | NONE =>
                  if depthHit depth then PlAst.Atom ("...", ns)
                  else PlAst.Compound (nm, [go (depth + 1) a1], ns)
            end
        | PlTerm.Str2 (fid, a1, a2) =>
            if depthHit depth then PlAst.Atom ("...", ns)
            else PlAst.Compound (functorName fid, [go (depth + 1) a1, go (depth + 1) a2], ns)
        | PlTerm.Str3 (fid, a1, a2, a3) =>
            if depthHit depth then PlAst.Atom ("...", ns)
            else PlAst.Compound (functorName fid, [go (depth + 1) a1, go (depth + 1) a2, go (depth + 1) a3], ns)
        | PlTerm.Str (fid, args) =>
            let
              val nm = functorName fid
              val argList = Vector.foldr op :: [] args
            in
              case checkNumVar (nm, argList) of
                SOME v => v
              | NONE =>
                  if depthHit depth then PlAst.Atom ("...", ns)
                  else PlAst.Compound (nm, List.map (go (depth + 1)) argList, ns)
            end
        | PlTerm.Dict (tg, kvsRef) =>
            if depthHit depth then PlAst.Atom ("...", ns)
            else
              let
                val tgAst = go (depth + 1) tg
                val pairs = Vector.foldr (fn ((k, v), acc) => (atomStr k, go (depth + 1) v) :: acc) [] (!kvsRef)
              in
                PlAst.Dict (tgAst, pairs, ns)
              end
    in
      go 0 root
    end

  fun formatTermFactored
      (sess : ReplSession.session, t : PlTerm.term, ropts : render_opts,
       varNameMap : (PlTerm.binding ref * string) list,
       cycleNameMap : (PlTerm.binding ref * string) list,
       expandRootCell : PlTerm.binding ref option) : string =
    let
      val st = WI.state (#vm sess)
      val env = #env sess
      fun fallback () =
        let
          val ast = termToAstFactored (st, t, ropts, varNameMap, cycleNameMap, expandRootCell)
          val popts : PlPrint.options = {
            quoted = #quoted ropts,
            ignoreOps = #ignoreOps ropts,
            numbervars = #numbervars ropts,
            maxDepth = NONE,
            opTable = !(#ops env)
          }
        in
          PlPrint.showTerm popts ast
        end
    in
      if #portray ropts andalso null cycleNameMap then
        case PlBuiltins.portrayTerm (env, t) of
          SOME s => s
        | NONE =>
            if null varNameMap andalso not (#ignoreOps ropts) then
              ReplSession.termToDisplayString (sess, t, {
                quoted = #quoted ropts,
                portray = true,
                maxDepth = #maxDepth ropts
              })
            else fallback ()
      else if #portray ropts then
        case PlBuiltins.portrayTerm (env, t) of
          SOME s => s
        | NONE => fallback ()
      else fallback ()
    end

  (* ---- Attributed-variable residual goal extraction ---- *)

  fun hasAnyAttvar (terms : PlTerm.term list) : bool =
    List.exists (fn tm =>
      List.exists (fn vt =>
        case PlTerm.deref vt of
          PlTerm.Var cell =>
            (case !cell of
               PlTerm.Unbound (_, _, PlTerm.AttrEntry _) => true
             | _ => false)
        | _ => false) (PlTerm.termVariables tm)) terms

  fun extractResidualGoals (sess : ReplSession.session, values : PlTerm.term list)
                           : PlTerm.term list * PlTerm.term list =
    let
      val opts = ReplSession.currentOpts sess
      val vm = #vm sess
      val st = WI.state vm
      val copyTerm3Pi : W.pi = {module = "attvar", name = "copy_term", arity = 3}
    in
      if not (RprologOptions.needsAttvar opts)
         orelse not (WI.hasProcedure (vm, copyTerm3Pi))
         orelse not (hasAnyAttvar values)
      then (values, [])
      else
        let
          val savedDbg = WI.isDebugActive vm
          val () = WI.setDebugActive (vm, false)
          val origList = PlTerm.makeList values
          val copyOut = PlTerm.freshVar st
          val goalsOut = PlTerm.freshVar st
          val res =
            (WI.runFirst (vm, copyTerm3Pi, [origList, copyOut, goalsOut]))
            handle _ => WI.Failure
          val () = WI.setDebugActive (vm, savedDbg)
        in
          case res of
            WI.Success [_, copyListT, goalsListT] =>
              let
                val copiedVals = termListToSml copyListT
                val rawGoals = termListToSml goalsListT
                val filteredGoals =
                  List.filter (fn g =>
                    case PlTerm.deref g of
                      PlTerm.Atom aid => aid <> PlTerm.atomTrue
                    | _ => true) rawGoals
              in
                if List.length copiedVals = List.length values then
                  (copiedVals, filteredGoals)
                else (values, filteredGoals)
              end
          | _ => (values, [])
        end
    end

  (* ---- WFS undefined residual program extraction ---- *)

  fun extractWfsResiduals (sess : ReplSession.session) : PlTerm.term list =
    let
      val opts = ReplSession.currentOpts sess
      val vm = #vm sess
      val env = #env sess
      val st = WI.state vm
      val delayStackPi : W.pi = {module = "tabling", name = "$tbl_delay_stack", arity = 1}
      val resGoalsPi : W.pi = {module = "tabling", name = "residual_goals", arity = 1}
      val delaysResPi : W.pi = {module = "tabling", name = "delays_residual_program", arity = 2}
    in
      if not (RprologOptions.hasExt (opts, "tabling"))
         orelse not (flagBool (sess, "toplevel_list_wfs_residual_program", true))
      then []
      else
        let
          val snap = PlDb.snapshot (#db env, delayStackPi, NONE)
          val hasNonEmptyDelay =
            case #clauses snap of
              [] => false
            | cl :: _ =>
                (case PlTerm.strArg (#head cl, 0) of
                   SOME arg =>
                     (case PlTerm.deref arg of
                        PlTerm.List _ => true
                      | _ => false)
                 | NONE => false)
        in
          if not hasNonEmptyDelay orelse not (WI.hasProcedure (vm, resGoalsPi)) then []
          else
            let
              val savedDbg = WI.isDebugActive vm
              val () = WI.setDebugActive (vm, false)
              val gsVar = PlTerm.freshVar st
              val r1 = (WI.runFirst (vm, resGoalsPi, [gsVar])) handle _ => WI.Failure
              val clauses =
                case r1 of
                  WI.Success [gsListT] =>
                    let val goals = termListToSml gsListT in
                      if null goals then []
                      else if WI.hasProcedure (vm, delaysResPi) then
                        let
                          fun listToConj [] = PlTerm.Atom PlTerm.atomTrue
                            | listToConj [x] = x
                            | listToConj (x :: xs) =
                                let
                                  val fid = PlTerm.internFunctor (PlTerm.functors st, PlTerm.atomComma, 2)
                                in
                                  PlTerm.Str2 (fid, x, listToConj xs)
                                end
                          val conjT = listToConj goals
                          val clsVar = PlTerm.freshVar st
                          val r2 = (WI.runFirst (vm, delaysResPi, [conjT, clsVar])) handle _ => WI.Failure
                        in
                          case r2 of
                            WI.Success [_, clsListT] =>
                              let val cs = termListToSml clsListT in
                                if null cs then goals else cs
                              end
                          | _ => goals
                        end
                      else goals
                    end
                | _ => []
              val () = WI.setDebugActive (vm, savedDbg)
            in
              clauses
            end
        end
    end

  (* ---- Build formatted answer document ---- *)

  fun renderDoc (d : string Pretty.doc) : string =
    let
      val w = ReplFront.width 80
      val stack : string list ref = ref []
    in
      if ReplFront.isBasic () then Pretty.render w d
      else
        let
          fun piece (Pretty.Text s) =
                (case !stack of
                   role :: _ => ReplFront.paint role s
                 | [] => s)
            | piece (Pretty.Newline indent) = "\n" ^ CharVector.tabulate (indent, fn _ => #" ")
            | piece (Pretty.Begin role) = (stack := role :: !stack; "")
            | piece Pretty.End = (case !stack of _ :: r => stack := r | [] => (); "")
        in
          String.concat (List.map piece (Pretty.layout w d))
        end
    end

  fun buildAnswerText
      (sess : ReplSession.session, varNames : string list, rawValues : PlTerm.term list,
       ropts : render_opts) : string =
    let
      val printAnon = flagBool (sess, "toplevel_print_anon", true)
      val factorized = flagBool (sess, "toplevel_print_factorized", false)
      val (effValues, residualGoals) = extractResidualGoals (sess, rawValues)
      val wfsClauses = extractWfsResiduals sess

      (* Filter variables according to `toplevel_print_anon`. *)
      val pairs0 = ListPair.zip (varNames, effValues)
      val visiblePairs =
        List.filter (fn (nm, _) =>
          nm <> "_" andalso (printAnon orelse not (String.isPrefix "_" nm))) pairs0

      (* Assign canonical names to unbound query variables & detect equal-var pairs (`X = Y`). *)
      val varNameMapRev : (PlTerm.binding ref * string) list ref = ref []
      val eqPairsRev : (string * string) list ref = ref []
      val boundEntriesRev : (string * PlTerm.term) list ref = ref []
      fun lookupVarCell c =
        case List.find (fn (k, _) => k = c) (!varNameMapRev) of
          SOME (_, nm) => SOME nm
        | NONE => NONE

      val () =
        List.app (fn (nm, tm) =>
          case PlTerm.deref tm of
            PlTerm.Var cell =>
              (case lookupVarCell cell of
                 NONE => varNameMapRev := (cell, nm) :: !varNameMapRev
               | SOME firstName => eqPairsRev := (firstName, nm) :: !eqPairsRev)
          | _ => boundEntriesRev := (nm, tm) :: !boundEntriesRev) visiblePairs

      val varNameMap = List.rev (!varNameMapRev)
      val eqPairs = List.rev (!eqPairsRev)
      val boundEntries = List.rev (!boundEntriesRev)

      (* Discover cyclic roots and (if factorized) shared DAG subterms. *)
      val boundTerms = List.map #2 boundEntries
      val cycleCells = findCycleCells boundTerms
      val extraCells =
        if factorized then
          let
            val sh = findSharedCells boundTerms
          in
            cycleCells @ List.filter (fn c => not (List.exists (fn x => x = c) cycleCells)) sh
          end
        else cycleCells

      (* Map each cycle/shared cell to either an existing query var name (when equivalent)
         or a fresh synthetic `_S1`, `_S2`, ... binding. *)
      val nextSynth = ref 1
      val cycleNameMapRev : (PlTerm.binding ref * string) list ref = ref []
      val synthBindingsRev : (string * PlTerm.binding ref * PlTerm.term) list ref = ref []
      val rootCellForVar : (string * PlTerm.binding ref) list ref = ref []

      val () =
        List.app (fn cell =>
          let
            val cellTerm = PlTerm.Var cell
            val matchOpt =
              List.find (fn (nm, v) =>
                not (List.exists (fn (n0, _) => n0 = nm) (!rootCellForVar))
                andalso PlTerm.termEq (cellTerm, v)) boundEntries
          in
            case matchOpt of
              SOME (nm, _) =>
                (cycleNameMapRev := (cell, nm) :: !cycleNameMapRev;
                 rootCellForVar := (nm, cell) :: !rootCellForVar)
            | NONE =>
                let
                  val idx = !nextSynth
                  val () = nextSynth := idx + 1
                  val sname = "_S" ^ Int.toString idx
                  val inner =
                    case !cell of
                      PlTerm.Bound t => t
                    | _ => cellTerm
                in
                  cycleNameMapRev := (cell, sname) :: !cycleNameMapRev;
                  synthBindingsRev := (sname, cell, inner) :: !synthBindingsRev
                end
          end) extraCells

      val cycleNameMap = List.rev (!cycleNameMapRev)
      val synthBindings = List.rev (!synthBindingsRev)

      fun lookupRootCell nm =
        case List.find (fn (n0, _) => n0 = nm) (!rootCellForVar) of
          SOME (_, c) => SOME c
        | NONE => NONE

      (* Build Pretty docs for every line: bound vars, equal-var pairs, synthetic cycle defs, residual goals. *)
      val eqDocs : string Pretty.doc list =
        List.map (fn (a, b) =>
          Pretty.concat [
            Pretty.annotate ("repl.name", Pretty.text a),
            Pretty.text " = ",
            Pretty.annotate ("syn.type", Pretty.text b)
          ]) eqPairs

      val boundDocs : string Pretty.doc list =
        let
          fun groupBound ([], acc) = List.rev acc
            | groupBound ((nm, tm) :: rest, acc) =
                let
                  val isCycRoot = Option.isSome (lookupRootCell nm)
                  fun sameVal (nm2, tm2) =
                    not isCycRoot
                    andalso not (Option.isSome (lookupRootCell nm2))
                    andalso PlTerm.termEq (tm, tm2)
                  val (same, others) = List.partition sameVal rest
                  val names = nm :: List.map #1 same
                  val rhs = formatTermFactored (sess, tm, ropts, varNameMap, cycleNameMap, lookupRootCell nm)
                  fun mkChain [n] =
                        Pretty.concat [
                          Pretty.annotate ("repl.name", Pretty.text n),
                          Pretty.text " = ",
                          Pretty.nest 4 (Pretty.text rhs)
                        ]
                    | mkChain (n1 :: (r as n2 :: _)) =
                        Pretty.concat [
                          Pretty.annotate ("repl.name", Pretty.text n1),
                          Pretty.text " = ",
                          Pretty.annotate ("repl.name", Pretty.text n2),
                          Pretty.text ", ",
                          mkChain r
                        ]
                    | mkChain [] = Pretty.text ""
                in
                  groupBound (others, Pretty.group (mkChain names) :: acc)
                end
        in
          groupBound (boundEntries, [])
        end

      val synthDocs : string Pretty.doc list =
        List.map (fn (sname, cell, inner) =>
          let
            val rhs = formatTermFactored (sess, inner, ropts, varNameMap, cycleNameMap, SOME cell)
          in
            Pretty.group (Pretty.concat [
              Pretty.annotate ("repl.name", Pretty.text sname),
              Pretty.text " = ",
              Pretty.nest 4 (Pretty.text rhs)
            ])
          end) synthBindings

      val resGoalDocs : string Pretty.doc list =
        List.map (fn g =>
          let
            val txt = formatTermFactored (sess, g, ropts, varNameMap, cycleNameMap, NONE)
          in
            Pretty.text txt
          end) residualGoals

      val mainDocs = eqDocs @ boundDocs @ synthDocs @ resGoalDocs

      val mainStr =
        if null mainDocs then
          if null wfsClauses then ReplFront.paint "success" "true"
          else ""
        else
          let
            fun joinDocs [] = []
              | joinDocs [d] = [d]
              | joinDocs (d :: rest) = d :: Pretty.text "," :: Pretty.hardline :: joinDocs rest
          in
            renderDoc (Pretty.concat (joinDocs mainDocs))
          end

      val wfsStr =
        if null wfsClauses then ""
        else
          let
            val header = ReplFront.paint "warning" "% Undefined:"
            val clauseLines =
              List.map (fn cl =>
                "  " ^ formatTermFactored (sess, cl, ropts, varNameMap, [], NONE)) wfsClauses
            val block = header ^ "\n" ^ String.concatWith ",\n" clauseLines
          in
            if mainStr = "" then block else mainStr ^ ",\n" ^ block
          end
    in
      if wfsStr <> "" then wfsStr else mainStr
    end

  fun recordAcceptedBindings (sess : ReplSession.session, varNames : string list, values : PlTerm.term list) : unit =
    if not (flagBool (sess, "toplevel_bindings", true)) then ()
    else
      List.app (fn (nm, v) =>
        if nm = "_" orelse String.isPrefix "_" nm then ()
        else
          case PlTerm.deref v of
            PlTerm.Var _ => ()
          | _ => ReplSession.setVarBinding (sess, nm, v)) (ListPair.zip (varNames, values))

  fun printActionHelp () : unit =
    ReplFront.out
      (ReplFront.paint "help" "Actions:" ^ "\n" ^
       "  ;  Space  n  Tab   redo (next solution)\n" ^
       "  Enter  .  c        stop (accept solution)\n" ^
       "  a                  all remaining solutions\n" ^
       "  f                  next 5 solutions\n" ^
       "  w                  write (untruncated, without portray)\n" ^
       "  p                  print (with portray and answer_write_options)\n" ^
       "  t                  enable trace and redo\n" ^
       "  b                  enter nested break level\n" ^
       "  *                  show active choicepoints\n" ^
       "  h  ?               show this help\n")

  fun displayAndPrompt
      (sess : ReplSession.session,
       {varNames : string list, values : PlTerm.term list,
        hasMore : bool, modeRef : answer_mode ref}) : WI.sol_action =
    let
      val baseOpts = readAnswerWriteOpts sess
      val curOpts = ref baseOpts

      fun showAnswer () =
        let val txt = buildAnswerText (sess, varNames, values, !curOpts) in
          ReplFront.out txt
        end

      fun runPromptLoop () : WI.sol_action =
        let
          fun handleKey ev =
            case ev of
              Key.Named (Key.Enter, _) =>
                (ReplFront.out ".\n"; recordAcceptedBindings (sess, varNames, values); WI.SolStop)
            | Key.Named (Key.Tab, _) =>
                (ReplFront.out " ;\n"; WI.SolRedo)
            | Key.Char (cp, mods) =>
                if #ctrl mods orelse #alt mods then runPromptLoop ()
                else
                  (case cp of
                     59 (* ; *) => (ReplFront.out " ;\n"; WI.SolRedo)
                   | 32 (* Space *) => (ReplFront.out " ;\n"; WI.SolRedo)
                   | 110 (* n *) => (ReplFront.out " ;\n"; WI.SolRedo)
                   | 9 (* Tab *) => (ReplFront.out " ;\n"; WI.SolRedo)
                   | 46 (* . *) =>
                       (ReplFront.out ".\n"; recordAcceptedBindings (sess, varNames, values); WI.SolStop)
                   | 99 (* c *) =>
                       (ReplFront.out ".\n"; recordAcceptedBindings (sess, varNames, values); WI.SolStop)
                   | 97 (* a *) =>
                       (modeRef := ModeAll;
                        ReplFront.out " ;\n";
                        recordAcceptedBindings (sess, varNames, values);
                        WI.SolRedo)
                   | 102 (* f *) =>
                       (modeRef := ModeCount 5;
                        ReplFront.out " ;\n";
                        recordAcceptedBindings (sess, varNames, values);
                        WI.SolRedo)
                   | 119 (* w *) =>
                       (curOpts := {quoted = true, portray = false, ignoreOps = false,
                                    numbervars = true, maxDepth = NONE};
                        ReplFront.out "\n";
                        showAnswer ();
                        runPromptLoop ())
                   | 112 (* p *) =>
                       (curOpts := baseOpts;
                        ReplFront.out "\n";
                        showAnswer ();
                        runPromptLoop ())
                   | 116 (* t *) =>
                       (#traceEnabled sess := true;
                        #debugEnabled sess := true;
                        ReplFront.out " ;\n";
                        WI.SolTraceRedo)
                   | 98 (* b *) =>
                       (ReplFront.out "\n";
                        !(#onBreak sess) ();
                        showAnswer ();
                        runPromptLoop ())
                   | 42 (* * *) =>
                       (ReplFront.out "\n";
                        !showChoicepointsHook sess;
                        showAnswer ();
                        runPromptLoop ())
                   | 104 (* h *) =>
                       (ReplFront.out "\n"; printActionHelp (); showAnswer (); runPromptLoop ())
                   | 63 (* ? *) =>
                       (ReplFront.out "\n"; printActionHelp (); showAnswer (); runPromptLoop ())
                   | _ =>
                       (ReplFront.out "\n% Unknown action (h for help)\n";
                        showAnswer ();
                        runPromptLoop ()))
            | _ => runPromptLoop ()
        in
          case ReplFront.readKey {prompt = "", promptRole = "repl.ui"} of
            LineEdit.KeyInterrupted =>
              (ReplFront.out ".\n"; recordAcceptedBindings (sess, varNames, values); WI.SolStop)
          | LineEdit.KeyEnd =>
              (ReplFront.out ".\n"; recordAcceptedBindings (sess, varNames, values); WI.SolStop)
          | LineEdit.KeyEvent ev => handleKey ev
        end
    in
      showAnswer ();
      if not hasMore then
        (ReplFront.out ".\n";
         recordAcceptedBindings (sess, varNames, values);
         WI.SolStop)
      else
        case !modeRef of
          ModeAll =>
            (ReplFront.out " ;\n";
             recordAcceptedBindings (sess, varNames, values);
             WI.SolRedo)
        | ModeCount k =>
            if k > 1 then
              (modeRef := ModeCount (k - 1);
               ReplFront.out " ;\n";
               recordAcceptedBindings (sess, varNames, values);
               WI.SolRedo)
            else
              (modeRef := ModePrompt;
               runPromptLoop ())
        | ModePrompt => runPromptLoop ()
    end
end
