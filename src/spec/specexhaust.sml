(* exhaust.sml -- Section 4.11, restrictions 4.11.match and 4.11.valbind
   (reading 4.11.warnings): exhaustiveness and irredundancy by the usefulness
   algorithm on pattern matrices (Maranget), ported from src/elab/exhaust.sml
   over the spec's objects: the pattern phrases of a topdec's static
   derivation and the constructors of the context C each pattern was
   elaborated in.  A datatype's constructors are the VE of its type structure
   in C (Section 4.9); a record's labels are the row type the derivation gave
   the pattern (4.11 item 1); exceptions are an open domain.  The checks run
   over the finished derivation, after the top-level declaration's rows are
   closed, and report at the positions Rune reports: a fn or case at its
   expression, a redundant rule at its pattern, a binding at its pattern. *)
structure SpecExhaust =
struct
  open Term
  structure B = Builtins
  structure E = Engine

  datatype spat =
      Any
    | Cn of {name : string, hasArg : bool, siblings : (string * bool) list} * spat list
    | Const of string
    | Rec of spat list
    | Ref of spat
    | Exn of string * spat list
    | Or of spat list          (* the alternatives of an or-pattern (spec/ext/orpat.rs): a row of alternatives *)

  (* ---- the constructors of C ---- *)
  fun schemeBody sigma = (case deref sigma of Con ("forall", [_, b]) => deref b | b => b)
  fun resultTyName sigma = (case schemeBody sigma of
                              Con ("->", [_, r]) => (case deref r of Con ("con", [_, t]) => SOME (deref t) | _ => NONE)
                            | Con ("con", [_, t]) => SOME (deref t)
                            | _ => NONE)
  fun hasArgOf sigma = (case schemeBody sigma of Con ("->", _) => true | _ => false)
  (* the type structure (t, VE) of t in E, through the substructures *)
  fun findTyStr (e : term, t : term) : term option =
    let val (se, te, _) = B.envParts e
        fun inTE [] = NONE
          | inTE ((_, ts) :: rest) = (case deref ts of
                                        Con ("tuple", [th, ve]) => if equal (th, t) andalso not (List.null (B.mapOfT ve)) then SOME ve else inTE rest
                                      | _ => inTE rest)
        fun inSE [] = NONE
          | inSE ((_, e') :: rest) = (case findTyStr (e', t) of SOME ve => SOME ve | NONE => inSE rest)
    in case inTE (B.mapOfT te) of SOME ve => SOME ve | NONE => inSE (B.mapOfT se) end
  fun siblingsOf (c : term, longvid : term, sigma : term) : (string * bool) list =
    let
      val e = B.envOfAny c
      val name = Pretty.id longvid
    in
      case resultTyName sigma of
        NONE => [(name, hasArgOf sigma)]
      | SOME t =>
          (case findTyStr (e, t) of
             SOME ve => List.map (fn (vid, entry) => (Pretty.id vid, case deref entry of Con ("tuple", [s, _]) => hasArgOf s | _ => false)) (B.mapOfT ve)
           | NONE =>
               (* no type structure in scope names t: every constructor of C whose result is t *)
               let val (_, _, ve) = B.envParts e
               in List.mapPartial (fn (vid, entry) =>
                    case deref entry of
                      Con ("tuple", [s, is]) => if deref is = Con ("c", []) andalso (case resultTyName s of SOME t' => equal (t, t') | NONE => false)
                                                then SOME (Pretty.id vid, hasArgOf s) else NONE
                    | _ => NONE) (B.mapOfT ve)
               end)
    end
  (* ---- reading 4.11.exn-names (spec/rune/rune.rs): an exception constructor is known by its exception name, so an
     alias by rule 21 (exbind vid = longvid, rule 31) is the same constructor as the one it copies, and a rule over
     the alias after one over the original is redundant.  The static objects carry no exception names (rule 21 gives
     (sigma, e)), so the walk below keeps the aliases a program declares: an alias binding maps the vid to the root of
     the longvid, a fresh declaration (rule 30) drops any alias of the vid.  Under reading 4.11.exn-syntactic (the sml97
     layer, HaMLet's reading) constructors are compared by their long identifiers alone. ---- *)
  val exnNames = ref false
  val exnAliases : (string * string) list ref = ref []
  fun exnRoot (n : string) : string =
    let fun go (n, k) = if k > 100 then n else (case List.find (fn (a, _) => a = n) (!exnAliases) of SOME (_, r) => go (r, k + 1) | NONE => n)
    in go (n, 0) end
  fun exnName (longvid : term) : string = let val n = Pretty.id longvid in if !exnNames then exnRoot n else n end

  fun conInfo (c : term, longvid : term) : spat list -> spat =
    (case B.lookupVE (B.envOfAny c, longvid) of
       Con ("tuple", [sigma, is]) =>
         (case deref is of
            Con ("e", []) => (fn args => Exn (exnName longvid, args))
          | Con ("c", []) =>
              if (case resultTyName sigma of SOME t => isRefTyName t | NONE => false) then (fn args => Ref (case args of [a] => a | _ => Any))
              else let val sib = siblingsOf (c, longvid, sigma)
                   in fn args => Cn ({name = Pretty.id longvid, hasArg = hasArgOf sigma, siblings = sib}, args) end
          | _ => (fn _ => Any))
     | _ => (fn _ => Any))
    handle B.Undefined _ => (fn _ => Any)

  (* ---- patterns reduced from the derivation ---- *)
  fun kidsWithKey (E.D {kids, ...}, key) = List.filter (fn E.D {key = k, ...} => k = key) kids
  fun kidWithKey (d, key) = (case kidsWithKey (d, key) of k :: _ => SOME k | [] => NONE)

  fun simplify (d as E.D {rule, key, ins, phrase, outs, kids, ...}) : spat =
    let val c = (case ins of x :: _ => x | [] => Con ("Context", [emptySet, emptySet, B.emptyEnv]))
    in
      case deref phrase of
        Con ("pat/atpat", _) => (case kidWithKey (d, "static/atpat") of SOME k => simplify k | NONE => Any)
      | Con ("pat/longvid atpat", [v, _]) => conInfo (c, v) [case kidWithKey (d, "static/atpat") of SOME k => simplify k | NONE => Any]
      | Con ("pat/pat : ty", _) => (case kidWithKey (d, "static/pat") of SOME k => simplify k | NONE => Any)
      | Con ("pat/vid <: ty> as pat", _) => (case kidWithKey (d, "static/pat") of SOME k => simplify k | NONE => Any)
      | Con ("pat/$ atpat", _) => (case kidWithKey (d, "static/atpat") of SOME k => simplify k | NONE => Any)   (* the lazy layer: every suspension forces to a value of the pattern's type *)
      | Con ("atpat/_", []) => Any
      | Con ("atpat/scon", [s]) => Const (Pretty.scon s)
      | Con ("atpat/longvid", [v]) => if rule = 34 then Any else conInfo (c, v) []
      | Con ("atpat/( pat )", _) => (case kidWithKey (d, "static/pat") of SOME k => simplify k | NONE => Any)
      | Con ("atpat/( pat | orpat )", _) => Or (alternatives d)
      | Con ("atpat/{ <patrow> }", _) =>
          let
            (* the judgement's output (VE, tau) is one tuple term (rsparse keeps the book's pair) *)
            val tau = (case outs of
                         [t] => (case deref t of Con ("tuple", [_, tau]) => SOME tau | _ => NONE)
                       | [_, tau] => SOME tau
                       | _ => NONE)
            val labels = (case tau of
                            SOME tau => (case deref (SpecUnify.resolve tau) of Con ("rec", [row]) => List.map #1 (#1 (flatRow row)) | _ => [])
                          | NONE => [])
            (* the pattern of each label from the patrow derivation chain *)
            fun entries (pr : E.deriv) : (term * spat) list =
              (case pr of
                 E.D {phrase = ph, ...} =>
                   (case deref ph of
                      Con ("patrow/lab = pat <, patrow>", [l, _, _]) =>
                        (deref l, case kidWithKey (pr, "static/pat") of SOME k => simplify k | NONE => Any) ::
                        (case kidWithKey (pr, "static/patrow") of SOME k => entries k | NONE => [])
                    | _ => []))
            val es = (case kidWithKey (d, "static/patrow") of SOME k => entries k | NONE => [])
          in Rec (List.map (fn l => case List.find (fn (l', _) => equal (l, l')) es of SOME (_, p) => p | NONE => Any) labels) end
      | _ => Any
    end

  (* the alternatives of an or-pattern: the first pattern, then the rest (rules O1 and O2) *)
  and alternatives (d : E.deriv) : spat list =
    (case kidWithKey (d, "static/pat") of SOME k => [simplify k] | NONE => [Any])
    @ (case kidWithKey (d, "static/orpat") of SOME k => alternatives k | NONE => [])

  (* a pattern with or-patterns as the patterns without them: every choice of alternatives (reading OrPat.variables: the
     warnings of 4.11 count the alternatives of a rule together).
     The product's base case is `[nilOf]`, the empty list taken from the end of the list being expanded, not a `[[]]` of
     its own: MLKit 4.7.23's storage-mode analysis passes the regions of `simplify p` to `expand (simplify p)` (checkMatch,
     checkBinding) in the mode `atbot`, as if nothing lived in them, and a `[]` of type `spat list` written in that mode
     resets the region shared by the spats' pairs and lists, freeing the sub-patterns the product is combining (a
     segfault of the MLKit build on `fn (x, true) => x | (y, false) => y`; spec/notes/README.md).  An existing nil is a
     value and resets nothing. *)
  fun expand (p : spat) : spat list =
    let fun lastTail (l : spat list) : spat list = (case l of [] => l | _ :: r => lastTail r)
        fun product (nilOf : spat list, []) = [nilOf]
          | product (nilOf, ps :: rest) = List.concat (List.map (fn q => List.map (fn qs => q :: qs) (product (nilOf, rest))) ps)
    in
      case p of
        Or alts => List.concat (List.map expand alts)
      | Cn (i, args) => List.map (fn args' => Cn (i, args')) (product (lastTail args, List.map expand args))
      | Rec ps => List.map Rec (product (lastTail ps, List.map expand ps))
      | Ref a => List.map Ref (expand a)
      | Exn (n, args) => List.map (fn args' => Exn (n, args')) (product (lastTail args, List.map expand args))
      | _ => [p]
    end

  (* --- heads (constructors) of the first column --- *)
  datatype head = HCon of {name : string, hasArg : bool, siblings : (string * bool) list} | HConst of string | HRec of int | HRef | HExn of string * bool

  fun sameHead (h1, h2) =
    case (h1, h2) of
      (HCon a, HCon b) => #name a = #name b
    | (HConst a, HConst b) => a = b
    | (HRec _, HRec _) => true
    | (HRef, HRef) => true
    | (HExn (a, _), HExn (b, _)) => a = b
    | _ => false

  fun headOf (p : spat) : head option =
    case p of
      Any => NONE
    | Cn (i, _) => SOME (HCon i)
    | Const s => SOME (HConst s)
    | Rec ps => SOME (HRec (List.length ps))
    | Ref _ => SOME HRef
    | Exn (n, args) => SOME (HExn (n, not (List.null args)))
    | Or _ => NONE

  fun arity (h : head) : int =
    case h of
      HCon i => if #hasArg i then 1 else 0
    | HConst _ => 0
    | HRec n => n
    | HRef => 1
    | HExn (_, hasArg) => if hasArg then 1 else 0

  fun subpats (p : spat) : spat list =
    case p of Any => [] | Cn (_, args) => args | Const _ => [] | Rec ps => ps | Ref a => [a] | Exn (_, args) => args | Or _ => []

  fun anys n = List.tabulate (n, fn _ => Any)

  fun heads (rows : spat list list) : head list =
    List.foldl (fn (row, acc) =>
                   case row of
                     p :: _ => (case headOf p of
                                  SOME h => if List.exists (fn h' => sameHead (h, h')) acc then acc else acc @ [h]
                                | NONE => acc)
                   | [] => acc) [] rows

  fun complete (hs : head list) : bool =
    case hs of
      [] => false
    | HCon i :: _ => List.length hs >= List.length (#siblings i)
    | HRec _ :: _ => true
    | HRef :: _ => true
    | HConst _ :: _ => false
    | HExn _ :: _ => false

  fun specialize (h : head, rows : spat list list) : spat list list =
    List.mapPartial (fn row =>
                        case row of
                          p :: rest =>
                            (case headOf p of
                               NONE => SOME (anys (arity h) @ rest)
                             | SOME h' => if sameHead (h, h') then SOME (subpats p @ rest) else NONE)
                        | [] => NONE) rows

  fun default (rows : spat list list) : spat list list =
    List.mapPartial (fn row => case row of Any :: rest => SOME rest | _ => NONE) rows

  fun useful (rows : spat list list, q : spat list) : bool =
    case q of
      [] => List.null rows
    | q1 :: qs =>
        (case headOf q1 of
           SOME h => useful (specialize (h, rows), subpats q1 @ qs)
         | NONE =>
             let val hs = heads rows
             in if complete hs then List.exists (fn h => useful (specialize (h, rows), anys (arity h) @ qs)) hs
                else useful (default rows, qs)
             end)

  fun missingCon (hs : head list) : spat =
    case hs of
      HCon i :: _ =>
        (case List.find (fn (n, _) => not (List.exists (fn HCon j => #name j = n | _ => false) hs)) (#siblings i) of
           SOME (n, hasArg) => Cn ({name = n, hasArg = hasArg, siblings = #siblings i}, if hasArg then [Any] else [])
         | NONE => Any)
    | _ => Any

  fun missing (rows : spat list list, n : int) : spat list option =
    if n = 0 then (if List.null rows then SOME [] else NONE)
    else
      let val hs = heads rows
      in
        if complete hs then
          let
            fun try [] = NONE
              | try (h :: rest) =
                case missing (specialize (h, rows), arity h + n - 1) of
                  SOME v =>
                    let val k = arity h
                        val args = List.take (v, k)
                        val head = (case h of
                                      HCon i => Cn (i, args)
                                    | HConst s => Const s
                                    | HRec _ => Rec args
                                    | HRef => Ref (List.hd args)
                                    | HExn (nm, _) => Exn (nm, args))
                    in SOME (head :: List.drop (v, k)) end
                | NONE => try rest
          in try hs end
        else
          case missing (default rows, n - 1) of
            NONE => NONE
          | SOME rest => SOME (missingCon hs :: rest)
      end

  (* --- printing witnesses --- *)
  fun toString (p : spat) : string =
    case p of
      Any => "_"
    | Cn (i, []) => #name i
    | Cn (i, [Rec [a, b]]) => if #name i = "::" then atom a ^ " :: " ^ toString b else #name i ^ " " ^ atom (Rec [a, b])
    | Cn (i, [a]) => #name i ^ " " ^ atom a
    | Cn (i, _) => #name i
    | Const s => s
    | Rec ps => "(" ^ String.concatWith ", " (List.map toString ps) ^ ")"
    | Ref a => "ref " ^ atom a
    | Exn (n, []) => n
    | Exn (n, a :: _) => n ^ " " ^ atom a
    | Or ps => "(" ^ String.concatWith " | " (List.map toString ps) ^ ")"
  and atom p =
    case p of
      Cn (_, _ :: _) => "(" ^ toString p ^ ")"
    | Exn (_, _ :: _) => "(" ^ toString p ^ ")"
    | Ref _ => "(" ^ toString p ^ ")"
    | _ => toString p
  fun witnessString (v : spat list) = (case v of [w] => toString w | ws => String.concatWith " " (List.map atom ws))

  (* --- the checks over a derivation --- *)
  val warnings : (int * string) list ref = ref []
  fun warn (pos, msg) = warnings := (pos, msg) :: !warnings
  fun posOfD (E.D {phrase, ...}) = (case posOf phrase of SOME p => p | NONE => 0)

  (* the (pattern derivation, position) of each rule of a match, in order *)
  fun rulesOf (m : E.deriv) : (E.deriv * int) list =
    (case kidWithKey (m, "static/mrule") of
       SOME mr => (case kidWithKey (mr, "static/pat") of SOME p => [(p, posOfD p)] | NONE => [])
     | NONE => []) @
    (case kidWithKey (m, "static/match") of SOME m' => rulesOf m' | NONE => [])

  fun checkMatch (m : E.deriv, pos : int, exhaustive : bool) =
    let
      val rs = rulesOf m
      (* a rule's rows: one per choice of its or-patterns' alternatives; a rule is redundant when none of its rows is useful
         against the rows of the rules before it *)
      val rows = List.map (fn (p, _) => List.map (fn q => [q]) (expand (simplify p))) rs

      fun redundant (_, []) = ()
        | redundant (prev, (rrows, (_, rpos)) :: rest) =
            (if List.exists (fn row => useful (List.concat (List.rev prev), row)) rrows then () else warn (rpos, "redundant match rule");
             redundant (rrows :: prev, rest))
    in
      redundant ([], ListPair.zip (rows, rs));
      if exhaustive then
        (case missing (List.concat rows, 1) of
           SOME v => warn (pos, "match is not exhaustive (missing case: " ^ witnessString v ^ ")")
         | NONE => ())
      else ()
    end

  fun checkBinding (p : E.deriv) =
    (case missing (List.map (fn q => [q]) (expand (simplify p)), 1) of
       SOME v => warn (posOfD p, "binding is not exhaustive (missing case: " ^ witnessString v ^ ")")
     | NONE => ())

  (* walk the static derivation of a topdec; `top` holds through declarations (a top-level val is not reported) *)
  fun walk (d as E.D {rule, key, kids, phrase, ...}, top : bool) =
    let
      val _ = (case (key, rule) of
                 ("static/exp", 12) => (case kidWithKey (d, "static/match") of SOME m => checkMatch (m, posOfD d, true) | NONE => ())
               | ("static/exp", 10) => (case kidWithKey (d, "static/match") of SOME m => checkMatch (m, posOfD d, false) | NONE => ())
               | ("static/valbind", 25) => if top then () else (case kidWithKey (d, "static/pat") of SOME p => checkBinding p | NONE => ())
               | ("static/exbind", 30) => (case deref phrase of
                                             Con (_, v :: _) => exnAliases := List.filter (fn (a, _) => a <> Pretty.id v) (!exnAliases)
                                           | _ => ())
               | ("static/exbind", 31) => (case deref phrase of
                                             Con (_, v :: lv :: _) => exnAliases := (Pretty.id v, exnRoot (Pretty.id lv)) :: List.filter (fn (a, _) => a <> Pretty.id v) (!exnAliases)
                                           | _ => ())
               | _ => ())
      val top' = top andalso key <> "static/exp"
    in List.app (fn k => walk (k, top')) kids end

  fun check (d : E.deriv) : (int * string) list =
    (warnings := []; walk (d, true); List.rev (!warnings))

  (* ---- restriction 2.9.bindings over the derivation: no valbind binds the same identifier twice.  The check runs
     where identifier status is known (the corpus's pedantic_valbind_status: `val C = C and C = C` with C a
     constructor binds nothing twice): the VE of each pattern of rule 25's chain, whose domain holds the variables
     alone (rule 35 gives a constructor pattern the empty VE), against the VE of the rest of the chain. ---- *)
  fun veOfOuts (outs : term list) : term option =
    (case outs of
       [t] => (case deref t of Con ("tuple", [ve, _]) => SOME ve | Map _ => SOME t | _ => NONE)
     | ve :: _ => SOME ve
     | [] => NONE)
  fun duplicateBinding (d : E.deriv) : (int * string) option =
    let
      fun dom (ve : term) = List.map (fn (k, _) => Pretty.id k) (B.mapOfT ve)
      fun at (d as E.D {rule = 25, key = "static/valbind", phrase, ...}) =
            (case (kidWithKey (d, "static/pat"), kidWithKey (d, "static/valbind")) of
               (SOME (E.D {outs = po, ...}), SOME (E.D {outs = ro, ...})) =>
                 (case (veOfOuts po, veOfOuts ro) of
                    (SOME ve, SOME ve') =>
                      (case List.find (fn x => List.exists (fn y => x = y) (dom ve')) (dom ve) of
                         SOME x => SOME ((case posOf phrase of SOME p => p | NONE => 0), "duplicate variable '" ^ x ^ "' in val declaration")
                       | NONE => NONE)
                  | _ => NONE)
             | _ => NONE)
        | at _ = NONE
      fun go (d as E.D {kids, ...}) =
        (case at d of SOME r => SOME r | NONE => List.foldl (fn (k, acc) => case acc of SOME _ => acc | NONE => go k) NONE kids)
    in go d end

  (* ---- reading 4.11.program: the rows rule 38 left open in a topdec's derivation, with the position of the pattern
     row, for the check at the end of the program (specmain.sml) ---- *)
  fun openRows (d : E.deriv) : (int * term) list =
    let
      fun rowOfOuts (outs : term list) : term option =
        (case outs of
           [t] => (case deref t of Con ("tuple", [_, rho]) => SOME rho | _ => NONE)
         | [_, rho] => SOME rho
         | _ => NONE)
      (* a pattern row carries no position of its own: the nearest positioned phrase above it (the record pattern) *)
      fun go (pos : int) (d as E.D {rule, key, kids, phrase, outs, ...}, acc) =
        let val pos' = (case posOf phrase of SOME p => p | NONE => pos)
            val acc' = (case (key, rule, rowOfOuts outs) of
                          ("static/patrow", 38, SOME rho) => (pos', rho) :: acc
                        | _ => acc)
        in List.foldl (go pos') acc' kids end
    in List.rev (go 0 (d, [])) end
end
