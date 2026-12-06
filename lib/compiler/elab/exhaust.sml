(* Exhaustiveness and redundancy of matches (Definition, Section 4.11), by
   the usefulness algorithm on pattern matrices (Maranget, "Warnings for
   pattern matching"): a rule is redundant when its patterns are not useful
   with respect to the rules before it, and a match is not exhaustive when a
   row of wildcards is useful with respect to all rules. Reports are
   warnings; the match compiler still emits the Match/Bind tests.

   The first column of a matrix is indexed by its heads (an index, below),
   so that a specialisation costs the rows it keeps rather than every row:
   a match whose rules name N constructors or constants in their first
   column is checked in steps that grow with N, not N^2; a first column of
   a tuple or a record is spread into its fields first (spread, below), so
   that the index is of the first field's heads. Where that column is a
   wildcard or a variable in the rules before a rule, the rule is checked
   in their default matrix, whose index is kept as rules are added (a
   column of variables in every rule: steps that grow with the rules, not
   their square). A match is bounded by --match-work steps of the work done
   (a step a call, a row indexed, a row made and a pattern reduced), since
   usefulness is still exponential in the columns at worst. *)
structure Exhaust =
struct
  open Ast

  val workLimit = ref 100000000
  val () = CompilerState.cellRoot ("Exhaust.workLimit", workLimit)
  val workLeft = ref 0
  val () = CompilerState.cellRoot ("Exhaust.workLeft", workLeft)
  val workSpan = ref Source.noSpan
  val () = CompilerState.cellRoot ("Exhaust.workSpan", workSpan)
  fun startWork sp = (workSpan := sp; workLeft := !workLimit)
  fun step () =
    if !workLeft = 0 then
      Error.error (!workSpan, "match analysis exceeds " ^ Int.toString (!workLimit) ^ " steps")
    else workLeft := !workLeft - 1

  (* Patterns reduced to what matters for coverage. Records and tuples are
     single constructors whose arity is the number of fields (in sorted label
     order); lists are the constructors nil and ::. *)
  datatype spat =
      Any
    | Con of coninfo * spat list         (* datatype constructor, argument as a one-element list *)
    | Const of scon                      (* special constants: an infinite domain *)
    | Rec of spat list
    | Ref of spat
    | Exn of exninfo * spat list         (* exception constructors: an open domain *)

  (* the list's constructors, their tags as Types.tagNames numbers them *)
  fun listSiblings () = List.map (fn n => (n, n = "::")) (Types.listTagNames ())
  fun nilInfo () : coninfo = {name = "nil", tag = Types.nilTag (), hasArg = false, ncons = 2, isRef = false,
                              stamp = #stamp Types.listTycon, siblings = listSiblings ()}
  fun consInfo () : coninfo = {name = "::", tag = Types.consTag (), hasArg = true, ncons = 2, isRef = false,
                               stamp = #stamp Types.listTycon, siblings = listSiblings ()}

  fun info (slot : patinfo option ref, sp) =
    case !slot of
      SOME i => i
    | NONE => Error.bug ("pattern not annotated at " ^ Source.describe sp)

  fun simplify (p : pat) : spat =
    (step (); case p of
      PWild (_, _) => Any
    | PScon (sc, _, _, _) => Const sc
    | PVar (_, slot, sp, _) =>
        (case info (slot, sp) of
           PIVar _ => Any
         | PICon i => Con (i, [])
         | PIExn i => Exn (i, []))
    | PRecord (fields, flex, slot, sp, _) =>
        let
          val labels =
            if flex then
              (case !slot of
                 SOME t => (case Types.resolve t of
                              Types.TRecord fs => List.map #1 fs
                            | _ => Error.bug "flexible record pattern did not resolve to a record")
               | NONE => Error.bug ("flexible record pattern not annotated at " ^ Source.describe sp))
            else List.map #1 (Types.sortFields (List.map (fn (l, p, _) => (l, p)) fields))
        in
          Rec (List.map (fn l => case List.find (fn (l', _, _) => l' = l) fields of
                                   SOME (_, p, _) => simplify p
                                 | NONE => Any) labels)
        end
    | PTuple (ps, _, _) => Rec (List.map simplify ps)
    | PList ([], _, _) => Con (nilInfo (), [])
    | PList (p :: rest, sp, _) => Con (consInfo (), [Rec [simplify p, simplify (PList (rest, sp, noId))]])
    | PApp (_, slot, arg, sp, _) =>
        (case info (slot, sp) of
           PICon i => if #isRef i then Ref (simplify arg) else Con (i, [simplify arg])
         | PIExn i => Exn (i, [simplify arg])
         | PIVar _ => Error.bug "constructor application pattern annotated as variable")
    | PTyped (p, _, _, _) => simplify p
    | PLayered (_, _, p, _, _, _) => simplify p
    | POr _ => Error.bug "an or-pattern not expanded into its alternatives")

  (* --- heads (constructors) of the first column --- *)
  datatype head =
      HCon of coninfo
    | HConst of scon
    | HRec of int
    | HRef
    | HExn of exninfo

  fun exnKey (i : exninfo) = case #builtin i of SOME k => ~(k + 1) | NONE => #stamp i

  fun sameHead (h1, h2) =
    case (h1, h2) of
      (HCon a, HCon b) => #tag a = #tag b
    | (HConst a, HConst b) => sconToString a = sconToString b
    | (HRec _, HRec _) => true
    | (HRef, HRef) => true
    | (HExn a, HExn b) => exnKey a = exnKey b
    | _ => false

  (* A head as a key: two heads are the same head (sameHead) exactly when
     their keys are equal. *)
  fun headKey (h : head) : string =
    case h of
      HCon i => "c" ^ Int.toString (#tag i)
    | HConst sc => "k" ^ sconToString sc
    | HRec _ => "r"
    | HRef => "f"
    | HExn i => "e" ^ Int.toString (exnKey i)

  fun headOf (p : spat) : head option =
    case p of
      Any => NONE
    | Con (i, _) => SOME (HCon i)
    | Const sc => SOME (HConst sc)
    | Rec ps => SOME (HRec (List.length ps))
    | Ref _ => SOME HRef
    | Exn (i, _) => SOME (HExn i)

  fun arity (h : head) : int =
    case h of
      HCon i => if #hasArg i then 1 else 0
    | HConst _ => 0
    | HRec n => n
    | HRef => 1
    | HExn i => if #hasArg i then 1 else 0

  fun subpats (p : spat) : spat list =
    case p of
      Any => []
    | Con (_, args) => args
    | Const _ => []
    | Rec ps => ps
    | Ref a => [a]
    | Exn (_, args) => args

  fun anys n = List.tabulate (n, fn _ => (step (); Any))

  (* Does the set of heads cover the whole type? *)
  fun complete (hs : head list) : bool =
    case hs of
      [] => false
    | HCon i :: _ => List.length hs = #ncons i
    | HRec _ :: _ => true
    | HRef :: _ => true
    | HConst _ :: _ => false
    | HExn _ :: _ => false

  (* Specialisation by a head: the rows of the head, its patterns' arguments
     in its place, and the rows that begin with a wildcard, as many wildcards
     in its place; in the rows' order. For one specialisation, a pass over
     the rows. *)
  fun specialize (h : head, rows : spat list list) : spat list list =
    List.mapPartial (fn row =>
                        (step (); case row of
                          p :: rest =>
                            (case headOf p of
                               NONE => SOME (anys (arity h) @ rest)
                             | SOME h' => if sameHead (h, h') then SOME (subpats p @ rest) else NONE)
                        | [] => NONE)) rows

  (* A matrix's first column indexed: the rows of each head (by headKey) and
     the rows that begin with a wildcard, each row numbered in the matrix's
     order and each list latest first, and the distinct heads latest first.
     It makes the specialisations by every head of a column (a complete
     signature, or the search for a missing case) cost the rows they keep,
     and makes them the lists `specialize` would make; the heads come out in
     the order of their first appearance, as the rows give them, so that a
     missing case and its witness are the ones the rows name first. A row
     indexed is a step. *)
  type index = {rows : (int * spat list) list StringMap.map, wild : (int * spat list) list,
                heads : head list, next : int}

  val emptyIndex : index = {rows = StringMap.empty, wild = [], heads = [], next = 0}

  fun addRow (row : spat list, {rows, wild, heads, next} : index) : index =
    (step ();
     case row of
       p :: _ =>
         (case headOf p of
            NONE => {rows = rows, wild = (next, row) :: wild, heads = heads, next = next + 1}
          | SOME h =>
              let val key = headKey h
              in
                case StringMap.find (rows, key) of
                  SOME own => {rows = StringMap.insert (rows, key, (next, row) :: own), wild = wild, heads = heads,
                               next = next + 1}
                | NONE => {rows = StringMap.insert (rows, key, [(next, row)]), wild = wild, heads = h :: heads,
                           next = next + 1}
              end)
     | [] => {rows = rows, wild = wild, heads = heads, next = next + 1})

  fun indexOf (rows : spat list list) : index = List.foldl addRow emptyIndex rows

  (* The distinct heads of the first column, in order of first appearance. *)
  fun headsOf ({heads, ...} : index) : head list = List.rev heads

  (* specialize (h, rows) of the rows indexed: the head's rows and the
     wildcard rows merged back into the rows' order, a step a row made *)
  fun specializeIn (h : head, {rows, wild, ...} : index) : spat list list =
    let
      fun own (p :: rest) = subpats p @ rest
        | own [] = Error.bug "exhaust: an indexed row without a column"
      fun wildcard (_ :: rest) = anys (arity h) @ rest
        | wildcard [] = Error.bug "exhaust: an indexed row without a column"
      (* both lists latest first, so the merge makes the result earliest first *)
      fun merge ([], [], acc) = acc
        | merge ((_, r) :: rs, [], acc) = merge (rs, [], (step (); own r) :: acc)
        | merge ([], (_, w) :: ws, acc) = merge ([], ws, (step (); wildcard w) :: acc)
        | merge (rs as (i, r) :: rs', ws as (j, w) :: ws', acc) =
          if i > j then merge (rs', ws, (step (); own r) :: acc)
          else merge (rs, ws', (step (); wildcard w) :: acc)
    in merge (getOpt (StringMap.find (rows, headKey h), []), wild, []) end

  (* The default matrix of the rows indexed: the wildcard rows without their
     first column, in the rows' order, a step a row. *)
  fun defaultIn ({wild, ...} : index) : spat list list =
    List.foldl (fn ((_, _ :: rest), acc) => (step (); rest :: acc)
                 | ((_, []), acc) => acc) [] wild

  (* Is the vector q useful with respect to the rows (can it match a value none of them matches)? *)
  fun useful (rows : spat list list, q : spat list) : bool =
    (step (); case q of
      [] => List.null rows
    | q1 :: qs =>
        (case headOf q1 of
           SOME h => useful (specialize (h, rows), subpats q1 @ qs)
         | NONE => let val index = indexOf rows in usefulWildcard (index, qs, fn qs => useful (defaultIn index, qs)) end))

  (* Is a wildcard followed by qs useful with respect to the rows indexed:
     under some head, where the heads are the whole signature, or else in the
     default matrix, which inDefault asks. *)
  and usefulWildcard (index : index, qs : spat list, inDefault : spat list -> bool) : bool =
    let val hs = headsOf index
    in
      if complete hs then List.exists (fn h => useful (specializeIn (h, index), anys (arity h) @ qs)) hs
      else inDefault qs
    end

  (* The rows of the rules before a rule (checkRedundant): their index, and
     the same of their default matrix -- the rows that begin with a
     wildcard, without it -- given the wildcard rows indexed since a rule
     was last checked in it (`given`, the number of rows indexed then), so
     that a rule checked there costs the rows of its own heads in the next
     column and the rows added since, not a default matrix made again of
     every row before it (big-adts F2). A row given is a row made and a
     row indexed, as defaultIn's and indexOf's are. *)
  datatype earlier = Earlier of {index : index ref, default : earlier option ref, given : int ref}

  fun noRows () : earlier = Earlier {index = ref emptyIndex, default = ref NONE, given = ref 0}

  fun addEarlier (Earlier {index, ...} : earlier, row : spat list) : unit = index := addRow (row, !index)

  fun defaultOf (Earlier {index, default, given} : earlier) : earlier =
    let
      val d = case !default of SOME d => d | NONE => let val d = noRows () in default := SOME d; d end
      (* the wildcard rows indexed since, earliest first *)
      fun since ((i, row) :: rest, acc) = if i >= !given then since (rest, row :: acc) else acc
        | since ([], acc) = acc
    in
      List.app (fn _ :: rest => (step (); addEarlier (d, rest)) | [] => Error.bug "exhaust: an indexed row without a column")
               (since (#wild (!index), []));
      given := #next (!index);
      d
    end

  (* useful of the rows of the rules before a rule *)
  fun usefulIn (e as Earlier {index, ...} : earlier, q : spat list) : bool =
    (step (); case q of
      [] => #next (!index) = 0
    | q1 :: qs =>
        (case headOf q1 of
           SOME h => useful (specializeIn (h, !index), subpats q1 @ qs)
         | NONE => usefulWildcard (!index, qs, fn qs => usefulIn (defaultOf e, qs))))

  (* A constructor of the same datatype that does not occur among the heads:
     the first in the order of the datatype's constructors. *)
  fun missingCon (hs : head list) : spat =
    case hs of
      HCon i :: _ =>
        let
          val present =
            List.foldl (fn (HCon j, tags) => IntMap.insert (tags, #tag j, ()) | (_, tags) => tags) IntMap.empty hs
          fun find (_, []) = Any
            | find (t, (name, hasArg) :: rest) =
              if IntMap.member (present, t) then find (t + 1, rest)
              else Con ({name = name, tag = t, hasArg = hasArg, ncons = #ncons i, isRef = false, stamp = #stamp i,
                         siblings = #siblings i},
                        if hasArg then [Any] else [])
        in find (0, #siblings i) end
    | _ => Any

  (* A vector of n patterns matched by none of the rows, if any. *)
  fun missing (rows : spat list list, n : int) : spat list option =
    (step (); if n = 0 then (if List.null rows then SOME [] else NONE)
    else
      let val index = indexOf rows
          val hs = headsOf index
      in
        if complete hs then
          let
            fun try [] = NONE
              | try (h :: rest) =
                case missing (specializeIn (h, index), arity h + n - 1) of
                  SOME v =>
                    let val k = arity h
                        val args = List.take (v, k)
                        val head =
                          case h of
                            HCon i => Con (i, args)
                          | HConst sc => Const sc
                          | HRec _ => Rec args
                          | HRef => Ref (List.hd args)
                          | HExn i => Exn (i, args)
                    in SOME (head :: List.drop (v, k)) end
                | NONE => try rest
          in try hs end
        else
          case missing (defaultIn index, n - 1) of
            NONE => NONE
          | SOME rest => SOME (missingCon hs :: rest)
      end)

  (* --- printing witnesses --- *)
  fun toString (p : spat) : string =
    case p of
      Any => "_"
    | Con (i, []) => #name i
    | Con (i, [Rec [a, b]]) => if #name i = "::" then atom a ^ " :: " ^ toString b else #name i ^ " " ^ atom (Rec [a, b])
    | Con (i, [a]) => #name i ^ " " ^ atom a
    | Con (i, _) => #name i
    | Const sc => sconToString sc
    | Rec ps => "(" ^ String.concatWith ", " (List.map toString ps) ^ ")"
    | Ref a => "ref " ^ atom a
    | Exn (i, []) => #name i
    | Exn (i, a :: _) => #name i ^ " " ^ atom a
  and atom p =
    case p of
      Con (_, _ :: _) => "(" ^ toString p ^ ")"
    | Exn (_, _ :: _) => "(" ^ toString p ^ ")"
    | Ref _ => "(" ^ toString p ^ ")"
    | _ => toString p

  fun witnessString (v : spat list) =
    case v of
      [w] => toString w
    | ws => String.concatWith " " (List.map atom ws)

  (* --- entry points --- *)

  (* The rows of a rule: one for each alternative of its patterns (a rule
     without an or-pattern has one). *)
  fun rowsOf (pats : pat list) : spat list list =
    let
      fun choices [] = [[]]
        | choices (xs :: rest) =
          let val tails = choices rest
          in List.concat (List.map (fn x => List.map (fn t => x :: t) tails) xs) end
    in List.map (List.map simplify) (choices (List.map alternatives pats)) end

  (* The rules' first column spread into its fields while it is a tuple's
     or a record's (its one head HRec, a whole signature): each row's first
     pattern replaced by its fields, or a wildcard by as many wildcards, as
     the specialisation by HRec makes every row, in the rows' order. Done
     once for the match, where usefulness would specialise every row
     before a rule by HRec for each rule checked, so that the index is of a
     column whose heads tell the rows apart (a match on pairs of
     constructors: each rule checked in steps that grow with the rows of
     its own heads). The arities spread, the first first, which unspread
     makes a missing case whole again with, so that every warning and
     witness is the one the unspread rules give. A row spread is a step. *)
  fun spread (rules : spat list list list) : int list * spat list list list =
    let
      fun firstHead [] = NONE
        | firstHead ((p :: _) :: rows) = (case headOf p of SOME h => SOME h | NONE => firstHead rows)
        | firstHead ([] :: rows) = firstHead rows
      fun row k (p :: rest) = (step (); (case p of Any => anys k | _ => subpats p) @ rest)
        | row _ [] = []
      fun go (rules, ks) =
        case firstHead (List.concat rules) of
          SOME (HRec k) => go (List.map (List.map (row k)) rules, k :: ks)
        | _ => (List.rev ks, rules)
    in go (rules, []) end
  (* a vector of the spread columns made one of the columns before (the
     fields of each spread put back into its record, the last spread first),
     and the number of columns the spread makes of n *)
  fun unspread (ks : int list, v : spat list) : spat list =
    List.foldr (fn (k, v) => Rec (List.take (v, k)) :: List.drop (v, k)) v ks
  fun columns (ks : int list, n : int) : int = List.foldl (fn (k, n) => n + k - 1) n ks

  (* A rule is redundant when none of its rows is useful with respect to the
     rows of the rules before it (earlier), a rule added after it is
     checked. *)
  fun checkRedundant (rules : spat list list list, spans : Source.span list) : unit =
    let
      val prior = noRows ()
      fun go ([], _) = ()
        | go (rows :: rest, sp :: sps) =
          (if List.exists (fn row => usefulIn (prior, row)) rows then () else Error.warn (sp, "redundant match rule");
           List.app (fn row => addEarlier (prior, row)) rows;
           go (rest, sps))
        | go _ = ()
    in go (rules, spans) end

  (* A match of rules (fn, case: exhaustive and irredundant; handle: irredundant only). *)
  fun checkMatch (pats : pat list, sp : Source.span, exhaustive : bool) : unit =
    let val () = startWork sp
        val (ks, rules) = spread (List.map (fn p => rowsOf [p]) pats)
    in
      checkRedundant (rules, List.map spanOfPat pats);
      if exhaustive then
        case missing (List.concat rules, columns (ks, 1)) of
          SOME v => Error.warn (sp, "match is not exhaustive (missing case: " ^ witnessString (unspread (ks, v)) ^ ")")
        | NONE => ()
      else ()
    end

  (* The clauses of a fun declaration: one column per argument. *)
  fun checkClauses (clauses : pat list list, spans : Source.span list, sp : Source.span) : unit =
    case clauses of
      [] => ()
    | first :: _ =>
        let val () = startWork sp
            val (ks, rules) = spread (List.map rowsOf clauses)
        in
          checkRedundant (rules, spans);
          case missing (List.concat rules, columns (ks, List.length first)) of
            SOME v => Error.warn (sp, "match is not exhaustive (missing case: " ^ witnessString (unspread (ks, v)) ^ ")")
          | NONE => ()
        end

  (* A value binding pat = exp. *)
  fun checkBinding (p : pat, sp : Source.span) : unit =
    (startWork sp; case missing (rowsOf [p], 1) of
      SOME v => Error.warn (sp, "binding is not exhaustive (missing case: " ^ witnessString v ^ ")")
    | NONE => ())
end
