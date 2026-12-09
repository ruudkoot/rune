(* Shared Prolog runtime term representation, interned tables, trail, and
   cycle-safe term operations (pl_term_sig.sml).

   Implements: PL_TERM *)
structure PlTerm : PL_TERM =
struct
  datatype attr_entry =
      AttrEntry of int * term * attr_entry
    | AttrNil
  and binding =
      Unbound of int * int * attr_entry
    | Bound of term
  and term =
      Atom of int
    | Blob of int * int
    | Dict of term * (int * term) vector ref
    | Float of real
    | Int of IntInf.int
    | List of term * term
    | Rat of IntInf.int * IntInf.int
    | Str of int * term vector
    | Str1 of int * term
    | Str2 of int * term * term
    | Str3 of int * term * term * term
    | String of string
    | Var of binding ref

  (* ---- Well-known atom and blob identifiers ---- *)

  val atomNil = 0
  val atomCons = 1
  val atomComma = 2
  val atomSemi = 3
  val atomArrow = 4
  val atomCut = 5
  val atomTrue = 6
  val atomFail = 7
  val atomFalse = 8
  val atomError = 9
  val atomColon = 10
  val atomCurly = 11
  val atomUser = 12
  val atomNeck = 13
  val atomEq = 14
  val atomAttr = 15

  val wellKnownAtoms : string list =
    ["[]", ".", ",", ";", "->", "!", "true", "fail",
     "false", "error", ":", "{}", "user", ":-", "=", "attr"]

  val blobCont = 0
  val blobCut = 1
  val blobStream = 2
  val blobSolver = 3
  val blobTable = 4

  (* ---- Hash helpers (internal only; never exposed to iteration order) ---- *)

  fun hashString (s : string) : word =
    let
      val n = String.size s
      fun go (i, h) =
        if i >= n then h
        else
          let
            val c = Word.fromInt (Char.ord (String.sub (s, i)))
            val h' = Word.xorb (h, c)
          in
            go (i + 1, Word.* (h', 0w16777619))
          end
    in
      go (0, 0w2166136261)
    end

  fun hashPair (a : int, b : int) : word =
    let
      val wa = Word.fromInt a
      val wb = Word.fromInt b
    in
      Word.xorb (Word.* (wa, 0w2654435761), Word.* (wb, 0w2246822519))
    end

  fun bucketIndex (h : word, len : int) : int =
    Word.toInt (Word.mod (h, Word.fromInt len))

  (* ---- Interned atom table ---- *)

  type atom_table = {
    names : string array ref,
    count : int ref,
    buckets : (string * int) list array ref
  }

  fun growAtomNames (tbl : atom_table) : unit =
    let
      val old = !(#names tbl)
      val n = Array.length old
      val next = Array.array (n * 2, "")
      fun copy i =
        if i >= n then ()
        else (Array.update (next, i, Array.sub (old, i)); copy (i + 1))
    in
      copy 0;
      #names tbl := next
    end

  fun rehashAtoms (tbl : atom_table) : unit =
    let
      val old = !(#buckets tbl)
      val newLen = Array.length old * 2
      val next = Array.array (newLen, [])
      fun insert (s, id) =
        let
          val idx = bucketIndex (hashString s, newLen)
        in
          Array.update (next, idx, (s, id) :: Array.sub (next, idx))
        end
      val cnt = !(#count tbl)
      val names = !(#names tbl)
      fun go i =
        if i >= cnt then ()
        else (insert (Array.sub (names, i), i); go (i + 1))
    in
      go 0;
      #buckets tbl := next
    end

  fun emptyAtomTable () : atom_table =
    {names = ref (Array.array (64, "")),
     count = ref 0,
     buckets = ref (Array.array (128, []))}

  fun lookupAtom (tbl : atom_table, name : string) : int option =
    let
      val bs = !(#buckets tbl)
      val idx = bucketIndex (hashString name, Array.length bs)
      fun find [] = NONE
        | find ((s, id) :: rest) = if s = name then SOME id else find rest
    in
      find (Array.sub (bs, idx))
    end

  fun internAtom (tbl : atom_table, name : string) : int =
    case lookupAtom (tbl, name) of
      SOME id => id
    | NONE =>
        let
          val id = !(#count tbl)
          val () = if id >= Array.length (!(#names tbl)) then growAtomNames tbl else ()
          val () = Array.update (!(#names tbl), id, name)
          val () = #count tbl := id + 1
          val () =
            if (id + 1) * 2 > Array.length (!(#buckets tbl)) then rehashAtoms tbl
            else
              let
                val bs = !(#buckets tbl)
                val idx = bucketIndex (hashString name, Array.length bs)
              in
                Array.update (bs, idx, (name, id) :: Array.sub (bs, idx))
              end
        in
          id
        end

  fun newAtomTable () : atom_table =
    let
      val tbl = emptyAtomTable ()
      val () = List.app (fn s => ignore (internAtom (tbl, s))) wellKnownAtoms
    in
      tbl
    end

  fun atomTableFromVector (v : string vector) : atom_table =
    let
      val tbl = emptyAtomTable ()
      val n = Vector.length v
      fun go i =
        if i >= n then ()
        else (ignore (internAtom (tbl, Vector.sub (v, i))); go (i + 1))
    in
      go 0;
      tbl
    end

  fun atomName (tbl : atom_table, id : int) : string =
    if id < 0 orelse id >= !(#count tbl) then raise Subscript
    else Array.sub (!(#names tbl), id)

  fun atomCount (tbl : atom_table) : int = !(#count tbl)

  fun atomTableToVector (tbl : atom_table) : string vector =
    let
      val names = !(#names tbl)
    in
      Vector.tabulate (!(#count tbl), fn i => Array.sub (names, i))
    end

  (* ---- Interned functor table ---- *)

  type functor_table = {
    entries : (int * int) array ref,
    count : int ref,
    buckets : ((int * int) * int) list array ref
  }

  fun newFunctorTable () : functor_table =
    {entries = ref (Array.array (32, (0, 0))),
     count = ref 0,
     buckets = ref (Array.array (64, []))}

  fun growFunctorEntries (tbl : functor_table) : unit =
    let
      val old = !(#entries tbl)
      val n = Array.length old
      val next = Array.array (n * 2, (0, 0))
      fun copy i =
        if i >= n then ()
        else (Array.update (next, i, Array.sub (old, i)); copy (i + 1))
    in
      copy 0;
      #entries tbl := next
    end

  fun rehashFunctors (tbl : functor_table) : unit =
    let
      val old = !(#buckets tbl)
      val newLen = Array.length old * 2
      val next = Array.array (newLen, [])
      val cnt = !(#count tbl)
      val entries = !(#entries tbl)
      fun go i =
        if i >= cnt then ()
        else
          let
            val key = Array.sub (entries, i)
            val idx = bucketIndex (hashPair key, newLen)
          in
            Array.update (next, idx, (key, i) :: Array.sub (next, idx));
            go (i + 1)
          end
    in
      go 0;
      #buckets tbl := next
    end

  fun lookupFunctor (tbl : functor_table, atomId : int, arity : int) : int option =
    let
      val bs = !(#buckets tbl)
      val idx = bucketIndex (hashPair (atomId, arity), Array.length bs)
      fun find [] = NONE
        | find (((a, ar), id) :: rest) =
            if a = atomId andalso ar = arity then SOME id else find rest
    in
      find (Array.sub (bs, idx))
    end

  fun internFunctor (tbl : functor_table, atomId : int, arity : int) : int =
    case lookupFunctor (tbl, atomId, arity) of
      SOME id => id
    | NONE =>
        let
          val id = !(#count tbl)
          val () = if id >= Array.length (!(#entries tbl)) then growFunctorEntries tbl else ()
          val () = Array.update (!(#entries tbl), id, (atomId, arity))
          val () = #count tbl := id + 1
          val () =
            if (id + 1) * 2 > Array.length (!(#buckets tbl)) then rehashFunctors tbl
            else
              let
                val bs = !(#buckets tbl)
                val idx = bucketIndex (hashPair (atomId, arity), Array.length bs)
              in
                Array.update (bs, idx, ((atomId, arity), id) :: Array.sub (bs, idx))
              end
        in
          id
        end

  fun functorTableFromVector (v : (int * int) vector) : functor_table =
    let
      val tbl = newFunctorTable ()
      val n = Vector.length v
      fun go i =
        if i >= n then ()
        else
          let val (a, ar) = Vector.sub (v, i)
          in ignore (internFunctor (tbl, a, ar)); go (i + 1) end
    in
      go 0;
      tbl
    end

  fun functorInfo (tbl : functor_table, fid : int) : int * int =
    if fid < 0 orelse fid >= !(#count tbl) then raise Subscript
    else Array.sub (!(#entries tbl), fid)

  fun functorCount (tbl : functor_table) : int = !(#count tbl)

  fun functorTableToVector (tbl : functor_table) : (int * int) vector =
    let
      val entries = !(#entries tbl)
    in
      Vector.tabulate (!(#count tbl), fn i => Array.sub (entries, i))
    end

  (* ---- Runtime state and trail ---- *)

  datatype occurs_check = OccursFalse | OccursTrue | OccursError

  datatype unify_result = UnifyOk | UnifyFail | UnifyOccursError

  type wakeup = binding ref * attr_entry * term

  type forward_trail = (binding ref * binding) vector

  type state = {
    atoms : atom_table,
    functors : functor_table,
    trail : (binding ref * binding) option array ref,
    trail_top : int ref,
    cp_gen : int ref,
    prompt_depth : int ref,
    next_var_id : int ref,
    occurs_check : occurs_check ref,
    wakeups : wakeup list ref
  }

  fun newStateWith {atoms, functors, occurs_check} : state =
    {atoms = atoms,
     functors = functors,
     trail = ref (Array.array (64, NONE)),
     trail_top = ref 0,
     cp_gen = ref 0,
     prompt_depth = ref 0,
     next_var_id = ref 0,
     occurs_check = ref occurs_check,
     wakeups = ref []}

  fun newState () : state =
    newStateWith {atoms = newAtomTable (), functors = newFunctorTable (), occurs_check = OccursFalse}

  fun atoms (st : state) = #atoms st
  fun functors (st : state) = #functors st
  fun cpGen (st : state) = !(#cp_gen st)
  fun bumpCpGen (st : state) =
    let val g = !(#cp_gen st) + 1
    in #cp_gen st := g; g end
  fun promptDepth (st : state) = !(#prompt_depth st)
  fun enterPrompt (st : state) = #prompt_depth st := !(#prompt_depth st) + 1
  fun leavePrompt (st : state) =
    let val d = !(#prompt_depth st)
    in if d > 0 then #prompt_depth st := d - 1 else () end
  fun setPromptDepth (st : state, d : int) = #prompt_depth st := (if d < 0 then 0 else d)
  fun occursCheck (st : state) = !(#occurs_check st)
  fun setOccursCheck (st : state, m : occurs_check) = #occurs_check st := m

  fun pushTrail (st : state, entry : binding ref * binding) : unit =
    let
      val top = !(#trail_top st)
      val arr = !(#trail st)
      val arr' =
        if top < Array.length arr then arr
        else
          let
            val n = Array.length arr
            val next = Array.array (n * 2, NONE)
            fun copy i =
              if i >= n then ()
              else (Array.update (next, i, Array.sub (arr, i)); copy (i + 1))
          in
            copy 0;
            #trail st := next;
            next
          end
    in
      Array.update (arr', top, SOME entry);
      #trail_top st := top + 1
    end

  fun freshVar (st : state) : term =
    let
      val vid = !(#next_var_id st)
      val () = #next_var_id st := vid + 1
    in
      Var (ref (Unbound (vid, !(#cp_gen st), AttrNil)))
    end

  fun deref (Var (ref (Bound t))) = deref t
    | deref t = t

  fun hasAttrs AttrNil = false
    | hasAttrs (AttrEntry _) = true

  fun bind (st : state) (cell : binding ref, value : term) : unit =
    case !cell of
      Bound _ => ()
    | old as Unbound (_, vgen, attrs) =>
        (case value of
           Var cell' =>
             if cell = cell' then ()
             else
               let
                 val needTrail = vgen < !(#cp_gen st) orelse hasAttrs attrs orelse !(#prompt_depth st) > 0
               in
                 if needTrail then pushTrail (st, (cell, old)) else ();
                 cell := Bound value;
                 if hasAttrs attrs then #wakeups st := (cell, attrs, value) :: !(#wakeups st) else ()
               end
         | _ =>
             let
               val needTrail = vgen < !(#cp_gen st) orelse hasAttrs attrs orelse !(#prompt_depth st) > 0
             in
               if needTrail then pushTrail (st, (cell, old)) else ();
               cell := Bound value;
               if hasAttrs attrs then #wakeups st := (cell, attrs, value) :: !(#wakeups st) else ()
             end)

  fun attrLookup (AttrNil, _) = NONE
    | attrLookup (AttrEntry (m, v, rest), modId) =
        if m = modId then SOME v else attrLookup (rest, modId)

  fun attrInsert (AttrNil, modId, v) = AttrEntry (modId, v, AttrNil)
    | attrInsert (AttrEntry (m, oldV, rest), modId, v) =
        if m = modId then AttrEntry (modId, v, rest)
        else if modId < m then AttrEntry (modId, v, AttrEntry (m, oldV, rest))
        else AttrEntry (m, oldV, attrInsert (rest, modId, v))

  fun attrDelete (AttrNil, _) = (AttrNil, false)
    | attrDelete (AttrEntry (m, v, rest), modId) =
        if m = modId then (rest, true)
        else
          let val (rest', changed) = attrDelete (rest, modId)
          in (AttrEntry (m, v, rest'), changed) end

  fun putAttr (st : state) (t : term, modId : int, attrVal : term) : bool =
    case deref t of
      Var cell =>
        (case !cell of
           old as Unbound (vid, vgen, attrs) =>
             let
               val needTrail = vgen < !(#cp_gen st) orelse !(#prompt_depth st) > 0 orelse hasAttrs attrs
             in
               if needTrail then pushTrail (st, (cell, old)) else ();
               cell := Unbound (vid, vgen, attrInsert (attrs, modId, attrVal));
               true
             end
         | Bound _ => false)
    | _ => false

  fun getAttr (t : term, modId : int) : term option =
    case deref t of
      Var (ref (Unbound (_, _, attrs))) => attrLookup (attrs, modId)
    | _ => NONE

  fun delAttr (st : state) (t : term, modId : int) : unit =
    case deref t of
      Var cell =>
        (case !cell of
           old as Unbound (vid, vgen, attrs) =>
             let val (attrs', changed) = attrDelete (attrs, modId)
             in
               if changed then
                 (if vgen < !(#cp_gen st) orelse !(#prompt_depth st) > 0 orelse hasAttrs attrs
                  then pushTrail (st, (cell, old))
                  else ();
                  cell := Unbound (vid, vgen, attrs'))
               else ()
             end
         | Bound _ => ())
    | _ => ()

  fun hasWakeups (st : state) : bool =
    case !(#wakeups st) of
      [] => false
    | _ => true

  fun takeWakeups (st : state) : wakeup list =
    let val ws = List.rev (!(#wakeups st))
    in #wakeups st := []; ws end

  fun clearWakeups (st : state) : unit = #wakeups st := []

  fun trailMark (st : state) : int = !(#trail_top st)

  fun trailUndo (st : state) (mark : int) : unit =
    let
      val arr = !(#trail st)
      fun loop i =
        if i < mark then ()
        else
          (case Array.sub (arr, i) of
             SOME (cell, old) => (cell := old; Array.update (arr, i, NONE))
           | NONE => ();
           loop (i - 1))
      val top = !(#trail_top st)
    in
      if mark < top then
        (loop (top - 1);
         #trail_top st := mark)
      else ()
    end

  fun tidyTrail (st : state, mark : int, cutGen : int) : unit =
    let
      val m = if mark < 0 then 0 else mark
      val top = !(#trail_top st)
    in
      if top <= m orelse !(#prompt_depth st) > 0 then ()
      else
        let
          val arr = !(#trail st)
          fun clear i =
            if i >= top then ()
            else (Array.update (arr, i, NONE); clear (i + 1))
          fun compact (r, w) =
            if r >= top then
              (clear w;
               #trail_top st := w)
            else
              case Array.sub (arr, r) of
                NONE => compact (r + 1, w)
              | entry as SOME (_, Unbound (_, vgen, _)) =>
                  if vgen >= cutGen then compact (r + 1, w)
                  else
                    (if w <> r then Array.update (arr, w, entry) else ();
                     compact (r + 1, w + 1))
              | entry as SOME (_, Bound _) =>
                  (if w <> r then Array.update (arr, w, entry) else ();
                   compact (r + 1, w + 1))
        in
          compact (m, m)
        end
    end

  fun trailSlice (st : state) (mark : int) : forward_trail =
    let
      val arr = !(#trail st)
      val top = !(#trail_top st)
      fun contains ([], _) = false
        | contains ((c, _) :: rest, cell) = c = cell orelse contains (rest, cell)
      fun go (i, acc) =
        if i >= top then Vector.fromList (List.rev acc)
        else
          case Array.sub (arr, i) of
            NONE => go (i + 1, acc)
          | SOME (cell, _) =>
              if contains (acc, cell) then go (i + 1, acc)
              else go (i + 1, (cell, !cell) :: acc)
    in
      if mark >= top then Vector.fromList []
      else go (mark, [])
    end

  fun trailReplay (st : state) (slice : forward_trail) : unit =
    let
      val n = Vector.length slice
      fun go i =
        if i >= n then ()
        else
          let
            val (cell, saved) = Vector.sub (slice, i)
            val cur = !cell
          in
            pushTrail (st, (cell, cur));
            cell := saved;
            go (i + 1)
          end
    in
      go 0
    end

  (* ---- Helpers for floats, lists, and structures ---- *)

  fun isConsFunctor (st : state, fid : int) : bool =
    let val (a, ar) = functorInfo (#functors st, fid)
    in a = atomCons andalso ar = 2 end

  fun mkStr (fid : int, args : term vector) : term =
    case Vector.length args of
      1 => Str1 (fid, Vector.sub (args, 0))
    | 2 => Str2 (fid, Vector.sub (args, 0), Vector.sub (args, 1))
    | 3 => Str3 (fid, Vector.sub (args, 0), Vector.sub (args, 1), Vector.sub (args, 2))
    | _ => Str (fid, args)

  fun makeStr (st : state) (fid : int, args : term vector) : term =
    if Vector.length args = 2 andalso isConsFunctor (st, fid) then
      List (Vector.sub (args, 0), Vector.sub (args, 1))
    else
      mkStr (fid, args)

  fun strFunctor (t : term) : int option =
    case deref t of
      Str (fid, _) => SOME fid
    | Str1 (fid, _) => SOME fid
    | Str2 (fid, _, _) => SOME fid
    | Str3 (fid, _, _, _) => SOME fid
    | _ => NONE

  fun strArity (t : term) : int option =
    case deref t of
      Str (_, args) => SOME (Vector.length args)
    | Str1 _ => SOME 1
    | Str2 _ => SOME 2
    | Str3 _ => SOME 3
    | _ => NONE

  fun strArgs (t : term) : term vector option =
    case deref t of
      Str (_, args) => SOME args
    | Str1 (_, a) => SOME (Vector.fromList [a])
    | Str2 (_, a, b) => SOME (Vector.fromList [a, b])
    | Str3 (_, a, b, c) => SOME (Vector.fromList [a, b, c])
    | _ => NONE

  fun strArg (t : term, i : int) : term option =
    if i < 0 then NONE
    else
      case deref t of
        Str1 (_, a) => if i = 0 then SOME a else NONE
      | Str2 (_, a, b) =>
          (case i of 0 => SOME a | 1 => SOME b | _ => NONE)
      | Str3 (_, a, b, c) =>
          (case i of 0 => SOME a | 1 => SOME b | 2 => SOME c | _ => NONE)
      | Str (_, args) =>
          if i < Vector.length args then SOME (Vector.sub (args, i)) else NONE
      | List (h, tl) =>
          (case i of 0 => SOME h | 1 => SOME tl | _ => NONE)
      | _ => NONE

  fun makeList (ts : term list) : term =
    List.foldr (fn (h, acc) => List (h, acc)) (Atom atomNil) ts

  (* ISO TC3 / SWI-Prolog float identity: distinguishes -0.0 from +0.0,
     and handles NaN without raising IEEEReal.Unordered. *)
  fun floatEq (a : real, b : real) : bool =
    if Real.isNan a then Real.isNan b
    else if Real.isNan b then false
    else if Real.== (a, b) then
      if Real.== (a, 0.0) then Real.signBit a = Real.signBit b
      else true
    else false

  fun floatCompare (a : real, b : real) : order =
    if Real.isNan a then
      if Real.isNan b then EQUAL else LESS
    else if Real.isNan b then GREATER
    else
      case Real.compare (a, b) of
        EQUAL =>
          if Real.== (a, 0.0) then
            (case (Real.signBit a, Real.signBit b) of
               (true, false) => LESS
             | (false, true) => GREATER
             | _ => EQUAL)
          else EQUAL
      | ord => ord

  (* ---- Temporary marking guard for O(1) cycle-safe traversals ---- *)

  fun restoreCells (cells : (binding ref * binding) list) : unit =
    List.app (fn (cell, old) => cell := old) cells

  (* Follow bare `Bound (Var ...)` links without mutating; stops at an
     `Unbound` cell, a `Bound nonvar` cell, or a non-`Var` term. *)
  fun derefLastVar (t as Var cell) : term =
        (case !cell of
           Bound (t' as Var _) => derefLastVar t'
         | _ => t)
    | derefLastVar t = t

  (* ---- Cycle-safe occurs check ---- *)

  fun occursIn (target : binding ref, root : term) : bool =
    let
      val saved : (binding ref * binding) list ref = ref []
      fun go t =
        case derefLastVar t of
          Var cell =>
            if cell = target then true
            else
              (case !cell of
                 Unbound (_, ~1, _) => false
               | Unbound _ => false
               | old as Bound inner =>
                   (saved := (cell, old) :: !saved;
                    cell := Unbound (~1, ~1, AttrNil);
                    go inner))
        | List (h, tl) => go h orelse go tl
        | Str1 (_, a) => go a
        | Str2 (_, a, b) => go a orelse go b
        | Str3 (_, a, b, c) => go a orelse go b orelse go c
        | Str (_, args) =>
            let
              val n = Vector.length args
              fun loop i = if i >= n then false else go (Vector.sub (args, i)) orelse loop (i + 1)
            in loop 0 end
        | Dict (tag, kvsRef) =>
            if go tag then true
            else
              let
                val kvs = !kvsRef
                val n = Vector.length kvs
                fun loop i =
                  if i >= n then false
                  else go (#2 (Vector.sub (kvs, i))) orelse loop (i + 1)
              in loop 0 end
        | _ => false
      val res = (go root) handle e => (restoreCells (!saved); raise e)
    in
      restoreCells (!saved);
      res
    end

  (* ---- Finite term-graph extraction for cyclic operations ---- *)

  datatype gnode =
      GVar of binding ref * int * int * attr_entry
    | GAtom of int
    | GBlob of int * int
    | GFloat of real
    | GInt of IntInf.int
    | GRat of IntInf.int * IntInf.int
    | GString of string
    | GList of int * int
    | GStr of int * int vector
    | GDict of int * (int * int) vector

  fun extractGraph (stOpt : state option, t1 : term, t2 : term) : gnode array * int * int * int =
    let
      val nodes : gnode array ref = ref (Array.array (32, GAtom 0))
      val count : int ref = ref 0
      val saved : (binding ref * binding) list ref = ref []
      fun alloc gn =
        let
          val id = !count
          val arr = !nodes
          val arr' =
            if id < Array.length arr then arr
            else
              let
                val n = Array.length arr
                val next = Array.array (n * 2, GAtom 0)
                fun copy i =
                  if i >= n then ()
                  else (Array.update (next, i, Array.sub (arr, i)); copy (i + 1))
              in
                copy 0;
                nodes := next;
                next
              end
        in
          Array.update (arr', id, gn);
          count := id + 1;
          id
        end
      fun setNode (id, gn) = Array.update (!nodes, id, gn)
      fun isConsFid fid =
        case stOpt of
          NONE => false
        | SOME st => isConsFunctor (st, fid)
      fun buildNonvar t =
        case t of
          Atom a => GAtom a
        | Blob (k, h) => GBlob (k, h)
        | Float f => GFloat f
        | Int z => GInt z
        | Rat (p, q) => GRat (p, q)
        | String s => GString s
        | List (h, tl) => GList (intern h, intern tl)
        | Str1 (fid, a) => GStr (fid, Vector.fromList [intern a])
        | Str2 (fid, a, b) =>
            if isConsFid fid then GList (intern a, intern b)
            else GStr (fid, Vector.fromList [intern a, intern b])
        | Str3 (fid, a, b, c) => GStr (fid, Vector.fromList [intern a, intern b, intern c])
        | Str (fid, args) =>
            if Vector.length args = 2 andalso isConsFid fid then
              GList (intern (Vector.sub (args, 0)), intern (Vector.sub (args, 1)))
            else
              GStr (fid, Vector.map intern args)
        | Dict (tag, kvsRef) =>
            GDict (intern tag, Vector.map (fn (k, v) => (k, intern v)) (!kvsRef))
        | Var _ => GAtom ~1
      and intern t =
        case derefLastVar t of
          Var cell =>
            (case !cell of
               Unbound (idx, ~1, _) => idx
             | old as Unbound (vid, vgen, attrs) =>
                 let
                   val idx = alloc (GVar (cell, vid, vgen, attrs))
                 in
                   saved := (cell, old) :: !saved;
                   cell := Unbound (idx, ~1, AttrNil);
                   idx
                 end
             | old as Bound inner =>
                 let
                   val idx = alloc (GAtom ~1)
                   val () = saved := (cell, old) :: !saved
                   val () = cell := Unbound (idx, ~1, AttrNil)
                   val gn = buildNonvar inner
                 in
                   setNode (idx, gn);
                   idx
                 end)
        | nonvar =>
            let
              val idx = alloc (GAtom ~1)
              val gn = buildNonvar nonvar
            in
              setNode (idx, gn);
              idx
            end
      val (n1, n2) = (intern t1, intern t2) handle e => (restoreCells (!saved); raise e)
      val () = restoreCells (!saved)
      val n = !count
      val arr = Array.tabulate (n, fn i => Array.sub (!nodes, i))
    in
      (arr, n, n1, n2)
    end

  (* Choose canonical representative among a list of unbound variables:
     prefer attributed variable, else older generation, else smallest var id. *)
  fun betterVar ((_, vid1, vgen1, a1), (_, vid2, vgen2, a2)) : bool =
    case (hasAttrs a1, hasAttrs a2) of
      (true, false) => true
    | (false, true) => false
    | _ =>
        if vgen1 < vgen2 then true
        else if vgen1 > vgen2 then false
        else vid1 < vid2

  fun pickWinner (v :: vs) =
        List.foldl (fn (x, best) => if betterVar (x, best) then x else best) v vs
    | pickWinner [] = raise Match

  (* ---- Huet Union-Find rational-tree unifier ---- *)

  fun unifyHuet (st : state, mode : occurs_check, t1 : term, t2 : term) : unify_result =
    let
      val (nodes, n, n1, n2) = extractGraph (SOME st, t1, t2)
      val parent = Array.tabulate (n, fn i => i)
      val rep = Array.tabulate (n, fn i => Array.sub (nodes, i))
      val vars = Array.tabulate (n, fn i =>
        case Array.sub (nodes, i) of
          GVar info => [info]
        | _ => [])
      fun find x =
        let val p = Array.sub (parent, x)
        in
          if p = x then x
          else
            let val r = find p
            in Array.update (parent, x, r); r end
        end
      fun mergeInto (fromRoot, toRoot) =
        (Array.update (parent, fromRoot, toRoot);
         Array.update (vars, toRoot, Array.sub (vars, fromRoot) @ Array.sub (vars, toRoot));
         Array.update (vars, fromRoot, []))
      fun solve [] = true
        | solve ((a, b) :: rest) =
            let
              val ra = find a
              val rb = find b
            in
              if ra = rb then solve rest
              else
                case (Array.sub (rep, ra), Array.sub (rep, rb)) of
                  (GVar _, GVar _) => (mergeInto (ra, rb); solve rest)
                | (GVar _, _) => (mergeInto (ra, rb); solve rest)
                | (_, GVar _) => (mergeInto (rb, ra); solve rest)
                | (GAtom x, GAtom y) =>
                    if x = y then (mergeInto (ra, rb); solve rest) else false
                | (GBlob (k1, h1), GBlob (k2, h2)) =>
                    if k1 = k2 andalso h1 = h2 then (mergeInto (ra, rb); solve rest) else false
                | (GFloat x, GFloat y) =>
                    if floatEq (x, y) then (mergeInto (ra, rb); solve rest) else false
                | (GInt x, GInt y) =>
                    if x = y then (mergeInto (ra, rb); solve rest) else false
                | (GRat (p1, q1), GRat (p2, q2)) =>
                    if p1 = p2 andalso q1 = q2 then
                      (mergeInto (ra, rb); solve rest)
                    else false
                | (GString x, GString y) =>
                    if x = y then (mergeInto (ra, rb); solve rest) else false
                | (GList (h1, tl1), GList (h2, tl2)) =>
                    (mergeInto (ra, rb); solve ((h1, h2) :: (tl1, tl2) :: rest))
                | (GStr (f1, v1), GStr (f2, v2)) =>
                    if f1 = f2 andalso Vector.length v1 = Vector.length v2 then
                      let
                        val len = Vector.length v1
                        fun pushArgs (i, wl) =
                          if i < 0 then wl
                          else pushArgs (i - 1, (Vector.sub (v1, i), Vector.sub (v2, i)) :: wl)
                      in
                        mergeInto (ra, rb);
                        solve (pushArgs (len - 1, rest))
                      end
                    else false
                | (GDict (tg1, kvs1), GDict (tg2, kvs2)) =>
                    if Vector.length kvs1 = Vector.length kvs2 then
                      let
                        val len = Vector.length kvs1
                        fun checkKeys (i, wl) =
                          if i < 0 then SOME wl
                          else
                            let
                              val (k1, u1) = Vector.sub (kvs1, i)
                              val (k2, u2) = Vector.sub (kvs2, i)
                            in
                              if k1 = k2 then checkKeys (i - 1, (u1, u2) :: wl)
                              else NONE
                            end
                      in
                        case checkKeys (len - 1, (tg1, tg2) :: rest) of
                          NONE => false
                        | SOME wl => (mergeInto (ra, rb); solve wl)
                      end
                    else false
                | _ => false
            end
      (* 3-color cycle check over quotient graph for OccursTrue / OccursError *)
      fun hasNewCycle () =
        let
          val color = Array.array (n, 0)  (* 0 = white, 1 = gray, 2 = black *)
          fun dfs c =
            let val r = find c
            in
              case Array.sub (color, r) of
                1 => true
              | 2 => false
              | _ =>
                  (Array.update (color, r, 1);
                   let
                     val cyc =
                       case Array.sub (rep, r) of
                         GList (h, tl) => dfs h orelse dfs tl
                       | GStr (_, args) =>
                           let
                             val len = Vector.length args
                             fun loop i =
                               if i >= len then false
                               else dfs (Vector.sub (args, i)) orelse loop (i + 1)
                           in loop 0 end
                       | GDict (tg, kvs) =>
                           if dfs tg then true
                           else
                             let
                               val len = Vector.length kvs
                               fun loop i =
                                 if i >= len then false
                                 else dfs (#2 (Vector.sub (kvs, i))) orelse loop (i + 1)
                             in loop 0 end
                       | _ => false
                   in
                     Array.update (color, r, 2);
                     cyc
                   end)
            end
          fun checkAll i =
            if i >= n then false
            else if find i = i andalso not (List.null (Array.sub (vars, i))) then
              dfs i orelse checkAll (i + 1)
            else checkAll (i + 1)
        in
          checkAll 0
        end
      fun materializeAll () =
        let
          val built : term option array = Array.array (n, NONE)
          val building : (binding ref * bool ref) option array = Array.array (n, NONE)
          fun mat c =
            let val r = find c
            in
              case Array.sub (built, r) of
                SOME t => t
              | NONE =>
                  (case Array.sub (building, r) of
                     SOME (knotCell, usedRef) => (usedRef := true; Var knotCell)
                   | NONE =>
                       let val vs = Array.sub (vars, r)
                       in
                         case Array.sub (rep, r) of
                           GVar _ =>
                             let
                               val winner = pickWinner vs
                               val wCell = #1 winner
                               val wTerm = Var wCell
                               val () = List.app (fn (cell, _, _, _) =>
                                 if cell = wCell then () else bind st (cell, wTerm)) vs
                             in
                               Array.update (built, r, SOME wTerm);
                               wTerm
                             end
                         | GAtom a =>
                             let val t = Atom a
                             in
                               List.app (fn (cell, _, _, _) => bind st (cell, t)) vs;
                               Array.update (built, r, SOME t);
                               t
                             end
                         | GBlob (k, h) =>
                             let val t = Blob (k, h)
                             in
                               List.app (fn (cell, _, _, _) => bind st (cell, t)) vs;
                               Array.update (built, r, SOME t);
                               t
                             end
                         | GFloat f =>
                             let val t = Float f
                             in
                               List.app (fn (cell, _, _, _) => bind st (cell, t)) vs;
                               Array.update (built, r, SOME t);
                               t
                             end
                         | GInt z =>
                             let val t = Int z
                             in
                               List.app (fn (cell, _, _, _) => bind st (cell, t)) vs;
                               Array.update (built, r, SOME t);
                               t
                             end
                         | GRat (p, q) =>
                             let val t = Rat (p, q)
                             in
                               List.app (fn (cell, _, _, _) => bind st (cell, t)) vs;
                               Array.update (built, r, SOME t);
                               t
                             end
                         | GString s =>
                             let val t = String s
                             in
                               List.app (fn (cell, _, _, _) => bind st (cell, t)) vs;
                               Array.update (built, r, SOME t);
                               t
                             end
                         | compound =>
                             let
                               val (knotCell, fromVars) =
                                 case vs of
                                   (cell, _, _, _) :: _ => (cell, true)
                                 | [] => (ref (Unbound (~1, 0, AttrNil)), false)
                               val usedRef = ref false
                               val () = Array.update (building, r, SOME (knotCell, usedRef))
                               val t =
                                 case compound of
                                   GList (h, tl) => List (mat h, mat tl)
                                 | GStr (fid, args) => makeStr st (fid, Vector.map mat args)
                                 | GDict (tg, kvs) =>
                                     Dict (mat tg, ref (Vector.map (fn (k, v) => (k, mat v)) kvs))
                                 | _ => raise Match
                               val () = Array.update (building, r, NONE)
                               val res =
                                 if fromVars then
                                   (List.app (fn (cell, _, _, _) => bind st (cell, t)) vs;
                                    Var knotCell)
                                 else if !usedRef then
                                   (knotCell := Bound t;
                                    Var knotCell)
                                 else t
                             in
                               Array.update (built, r, SOME res);
                               res
                             end
                       end)
            end
          fun go i =
            if i >= n then ()
            else
              (if find i = i andalso not (List.null (Array.sub (vars, i))) then
                 ignore (mat i)
               else ();
               go (i + 1))
        in
          go 0
        end
    in
      if not (solve [(n1, n2)]) then UnifyFail
      else if mode <> OccursFalse andalso hasNewCycle () then
        (case mode of
           OccursError => UnifyOccursError
         | _ => UnifyFail)
      else
        (materializeAll ();
         UnifyOk)
    end

  (* ---- Unification: fast acyclic path + Huet rational-tree fallback ---- *)

  datatype fast_outcome = FastOk | FastFail | FastOccurs | FastBudget

  fun unifyWithMode (st : state, mode : occurs_check, t1 : term, t2 : term) : unify_result =
    let
      val mark = trailMark st
      val savedWakeups = !(#wakeups st)
      val localUndo : (binding ref * binding) list ref = ref []
      fun bindLocal (cell, value) =
        (localUndo := (cell, !cell) :: !localUndo;
         bind st (cell, value))
      fun rollback () =
        (trailUndo st mark;
         restoreCells (!localUndo);
         localUndo := [];
         #wakeups st := savedWakeups)
      fun bindVarTo (cell, other) =
        case mode of
          OccursFalse => (bindLocal (cell, other); FastOk)
        | OccursTrue =>
            if occursIn (cell, other) then FastFail
            else (bindLocal (cell, other); FastOk)
        | OccursError =>
            if occursIn (cell, other) then FastOccurs
            else (bindLocal (cell, other); FastOk)
      fun bindTwoVars (c1, c2) =
        if c1 = c2 then FastOk
        else
          (case (!c1, !c2) of
             (Unbound (vid1, vgen1, a1), Unbound (vid2, vgen2, a2)) =>
               if betterVar ((c1, vid1, vgen1, a1), (c2, vid2, vgen2, a2)) then
                 (bindLocal (c2, Var c1); FastOk)
               else
                 (bindLocal (c1, Var c2); FastOk)
           | _ => FastOk)
      fun loop (budget, []) = FastOk
        | loop (budget, (a, b) :: rest) =
            if budget <= 0 then FastBudget
            else
              case (deref a, deref b) of
                (Var c1, Var c2) =>
                  (ignore (bindTwoVars (c1, c2)); loop (budget - 1, rest))
              | (Var c1, other) =>
                  (case bindVarTo (c1, other) of
                     FastOk => loop (budget - 1, rest)
                   | res => res)
              | (other, Var c2) =>
                  (case bindVarTo (c2, other) of
                     FastOk => loop (budget - 1, rest)
                   | res => res)
              | (Atom x, Atom y) =>
                  if x = y then loop (budget - 1, rest) else FastFail
              | (Int x, Int y) =>
                  if x = y then loop (budget - 1, rest) else FastFail
              | (Float x, Float y) =>
                  if floatEq (x, y) then loop (budget - 1, rest) else FastFail
              | (Rat (p1, q1), Rat (p2, q2)) =>
                  if p1 = p2 andalso q1 = q2 then loop (budget - 1, rest)
                  else FastFail
              | (String x, String y) =>
                  if x = y then loop (budget - 1, rest) else FastFail
              | (Blob (k1, h1), Blob (k2, h2)) =>
                  if k1 = k2 andalso h1 = h2 then loop (budget - 1, rest) else FastFail
              | (List (h1, tl1), List (h2, tl2)) =>
                  loop (budget - 1, (h1, h2) :: (tl1, tl2) :: rest)
              | (List (h1, tl1), Str2 (fid, h2, tl2)) =>
                  if isConsFunctor (st, fid) then
                    loop (budget - 1, (h1, h2) :: (tl1, tl2) :: rest)
                  else FastFail
              | (Str2 (fid, h1, tl1), List (h2, tl2)) =>
                  if isConsFunctor (st, fid) then
                    loop (budget - 1, (h1, h2) :: (tl1, tl2) :: rest)
                  else FastFail
              | (List (h1, tl1), Str (fid, args)) =>
                  if Vector.length args = 2 andalso isConsFunctor (st, fid) then
                    loop (budget - 1, (h1, Vector.sub (args, 0)) :: (tl1, Vector.sub (args, 1)) :: rest)
                  else FastFail
              | (Str (fid, args), List (h2, tl2)) =>
                  if Vector.length args = 2 andalso isConsFunctor (st, fid) then
                    loop (budget - 1, (Vector.sub (args, 0), h2) :: (Vector.sub (args, 1), tl2) :: rest)
                  else FastFail
              | (Str1 (f1, a1), Str1 (f2, a2)) =>
                  if f1 = f2 then loop (budget - 1, (a1, a2) :: rest) else FastFail
              | (Str2 (f1, a1, b1), Str2 (f2, a2, b2)) =>
                  if f1 = f2 then loop (budget - 1, (a1, a2) :: (b1, b2) :: rest) else FastFail
              | (Str3 (f1, a1, b1, c1), Str3 (f2, a2, b2, c2)) =>
                  if f1 = f2 then
                    loop (budget - 1, (a1, a2) :: (b1, b2) :: (c1, c2) :: rest)
                  else FastFail
              | (Str1 (f1, a1), Str (f2, v2)) =>
                  if f1 = f2 andalso Vector.length v2 = 1 then
                    loop (budget - 1, (a1, Vector.sub (v2, 0)) :: rest)
                  else FastFail
              | (Str (f1, v1), Str1 (f2, a2)) =>
                  if f1 = f2 andalso Vector.length v1 = 1 then
                    loop (budget - 1, (Vector.sub (v1, 0), a2) :: rest)
                  else FastFail
              | (Str2 (f1, a1, b1), Str (f2, v2)) =>
                  if f1 = f2 andalso Vector.length v2 = 2 then
                    loop (budget - 1, (a1, Vector.sub (v2, 0)) :: (b1, Vector.sub (v2, 1)) :: rest)
                  else FastFail
              | (Str (f1, v1), Str2 (f2, a2, b2)) =>
                  if f1 = f2 andalso Vector.length v1 = 2 then
                    loop (budget - 1, (Vector.sub (v1, 0), a2) :: (Vector.sub (v1, 1), b2) :: rest)
                  else FastFail
              | (Str3 (f1, a1, b1, c1), Str (f2, v2)) =>
                  if f1 = f2 andalso Vector.length v2 = 3 then
                    loop (budget - 1,
                          (a1, Vector.sub (v2, 0)) :: (b1, Vector.sub (v2, 1))
                          :: (c1, Vector.sub (v2, 2)) :: rest)
                  else FastFail
              | (Str (f1, v1), Str3 (f2, a2, b2, c2)) =>
                  if f1 = f2 andalso Vector.length v1 = 3 then
                    loop (budget - 1,
                          (Vector.sub (v1, 0), a2) :: (Vector.sub (v1, 1), b2)
                          :: (Vector.sub (v1, 2), c2) :: rest)
                  else FastFail
              | (Str (f1, v1), Str (f2, v2)) =>
                  if f1 = f2 andalso Vector.length v1 = Vector.length v2 then
                    let
                      val len = Vector.length v1
                      fun pushArgs (i, wl) =
                        if i < 0 then wl
                        else pushArgs (i - 1, (Vector.sub (v1, i), Vector.sub (v2, i)) :: wl)
                    in
                      loop (budget - 1, pushArgs (len - 1, rest))
                    end
                  else FastFail
              | (Dict (tg1, kvsRef1), Dict (tg2, kvsRef2)) =>
                  let
                    val kvs1 = !kvsRef1
                    val kvs2 = !kvsRef2
                  in
                    if Vector.length kvs1 = Vector.length kvs2 then
                      let
                        val len = Vector.length kvs1
                        fun pushKvs (i, wl) =
                          if i < 0 then SOME wl
                          else
                            let
                              val (k1, u1) = Vector.sub (kvs1, i)
                              val (k2, u2) = Vector.sub (kvs2, i)
                            in
                              if k1 = k2 then pushKvs (i - 1, (u1, u2) :: wl)
                              else NONE
                            end
                      in
                        case pushKvs (len - 1, (tg1, tg2) :: rest) of
                          NONE => FastFail
                        | SOME wl => loop (budget - 1, wl)
                      end
                    else FastFail
                  end
              | _ => FastFail
    in
      case loop (256, [(t1, t2)]) of
        FastOk => UnifyOk
      | FastFail => (rollback (); UnifyFail)
      | FastOccurs => (rollback (); UnifyOccursError)
      | FastBudget =>
          (rollback ();
           case unifyHuet (st, mode, t1, t2) of
             UnifyOk => UnifyOk
           | res => (rollback (); res))
    end

  fun unify (st : state) (t1 : term, t2 : term) : unify_result =
    unifyWithMode (st, !(#occurs_check st), t1, t2)

  fun unifyWithOccursCheck (st : state) (t1 : term, t2 : term) : unify_result =
    unifyWithMode (st, OccursTrue, t1, t2)

  (* ---- Cycle-safe termEq (==/2) ---- *)

  fun termEqGraph (t1 : term, t2 : term) : bool =
    let
      val (nodes, n, n1, n2) = extractGraph (NONE, t1, t2)
      val buckets = Array.array (128, [])
      fun pairKey (u, v) = Word.xorb (Word.* (Word.fromInt u, 0w2654435761), Word.fromInt v)
      fun seen (u, v) =
        let
          val idx = bucketIndex (pairKey (u, v), 128)
          fun find [] = false
            | find ((x, y) :: rest) = (x = u andalso y = v) orelse find rest
        in
          if find (Array.sub (buckets, idx)) then true
          else (Array.update (buckets, idx, (u, v) :: Array.sub (buckets, idx)); false)
        end
      fun eqNode (u, v) =
        if u = v then true
        else if seen (u, v) then true
        else
          case (Array.sub (nodes, u), Array.sub (nodes, v)) of
            (GVar (c1, _, _, _), GVar (c2, _, _, _)) => c1 = c2
          | (GAtom x, GAtom y) => x = y
          | (GBlob (k1, h1), GBlob (k2, h2)) => k1 = k2 andalso h1 = h2
          | (GFloat x, GFloat y) => floatEq (x, y)
          | (GInt x, GInt y) => x = y
          | (GRat (p1, q1), GRat (p2, q2)) => p1 = p2 andalso q1 = q2
          | (GString x, GString y) => x = y
          | (GList (h1, tl1), GList (h2, tl2)) => eqNode (h1, h2) andalso eqNode (tl1, tl2)
          | (GStr (f1, v1), GStr (f2, v2)) =>
              f1 = f2 andalso Vector.length v1 = Vector.length v2 andalso
              let
                val len = Vector.length v1
                fun loop i =
                  if i >= len then true
                  else eqNode (Vector.sub (v1, i), Vector.sub (v2, i)) andalso loop (i + 1)
              in loop 0 end
          | (GDict (tg1, kvs1), GDict (tg2, kvs2)) =>
              Vector.length kvs1 = Vector.length kvs2 andalso eqNode (tg1, tg2) andalso
              let
                val len = Vector.length kvs1
                fun loop i =
                  if i >= len then true
                  else
                    let
                      val (k1, a1) = Vector.sub (kvs1, i)
                      val (k2, a2) = Vector.sub (kvs2, i)
                    in
                      k1 = k2 andalso eqNode (a1, a2) andalso loop (i + 1)
                    end
              in loop 0 end
          | _ => false
      val _ = n
    in
      eqNode (n1, n2)
    end

  fun termEq (t1 : term, t2 : term) : bool =
    let
      exception BudgetExceeded
      fun go (budget, a, b) =
        if budget <= 0 then raise BudgetExceeded
        else
          case (deref a, deref b) of
            (Var c1, Var c2) => c1 = c2
          | (Atom x, Atom y) => x = y
          | (Int x, Int y) => x = y
          | (Float x, Float y) => floatEq (x, y)
          | (Rat (p1, q1), Rat (p2, q2)) => p1 = p2 andalso q1 = q2
          | (String x, String y) => x = y
          | (Blob (k1, h1), Blob (k2, h2)) => k1 = k2 andalso h1 = h2
          | (List (h1, tl1), List (h2, tl2)) =>
              go (budget - 1, h1, h2) andalso go (budget - 1, tl1, tl2)
          | (Str1 (f1, a1), Str1 (f2, a2)) =>
              f1 = f2 andalso go (budget - 1, a1, a2)
          | (Str2 (f1, a1, b1), Str2 (f2, a2, b2)) =>
              f1 = f2 andalso go (budget - 1, a1, a2) andalso go (budget - 1, b1, b2)
          | (Str3 (f1, a1, b1, c1), Str3 (f2, a2, b2, c2)) =>
              f1 = f2 andalso go (budget - 1, a1, a2)
              andalso go (budget - 1, b1, b2) andalso go (budget - 1, c1, c2)
          | (Str1 (f1, a1), Str (f2, v2)) =>
              f1 = f2 andalso Vector.length v2 = 1 andalso go (budget - 1, a1, Vector.sub (v2, 0))
          | (Str (f1, v1), Str1 (f2, a2)) =>
              f1 = f2 andalso Vector.length v1 = 1 andalso go (budget - 1, Vector.sub (v1, 0), a2)
          | (Str2 (f1, a1, b1), Str (f2, v2)) =>
              f1 = f2 andalso Vector.length v2 = 2
              andalso go (budget - 1, a1, Vector.sub (v2, 0))
              andalso go (budget - 1, b1, Vector.sub (v2, 1))
          | (Str (f1, v1), Str2 (f2, a2, b2)) =>
              f1 = f2 andalso Vector.length v1 = 2
              andalso go (budget - 1, Vector.sub (v1, 0), a2)
              andalso go (budget - 1, Vector.sub (v1, 1), b2)
          | (Str3 (f1, a1, b1, c1), Str (f2, v2)) =>
              f1 = f2 andalso Vector.length v2 = 3
              andalso go (budget - 1, a1, Vector.sub (v2, 0))
              andalso go (budget - 1, b1, Vector.sub (v2, 1))
              andalso go (budget - 1, c1, Vector.sub (v2, 2))
          | (Str (f1, v1), Str3 (f2, a2, b2, c2)) =>
              f1 = f2 andalso Vector.length v1 = 3
              andalso go (budget - 1, Vector.sub (v1, 0), a2)
              andalso go (budget - 1, Vector.sub (v1, 1), b2)
              andalso go (budget - 1, Vector.sub (v1, 2), c2)
          | (Str (f1, v1), Str (f2, v2)) =>
              f1 = f2 andalso Vector.length v1 = Vector.length v2 andalso
              let
                val len = Vector.length v1
                fun loop i =
                  if i >= len then true
                  else go (budget - 1, Vector.sub (v1, i), Vector.sub (v2, i)) andalso loop (i + 1)
              in loop 0 end
          | (Dict (tg1, kvsRef1), Dict (tg2, kvsRef2)) =>
              let
                val kvs1 = !kvsRef1
                val kvs2 = !kvsRef2
              in
                Vector.length kvs1 = Vector.length kvs2 andalso go (budget - 1, tg1, tg2) andalso
                let
                  val len = Vector.length kvs1
                  fun loop i =
                    if i >= len then true
                    else
                      let
                        val (k1, a1) = Vector.sub (kvs1, i)
                        val (k2, a2) = Vector.sub (kvs2, i)
                      in
                        k1 = k2 andalso go (budget - 1, a1, a2) andalso loop (i + 1)
                      end
                in loop 0 end
              end
          | _ => false
    in
      go (64, t1, t2)
      handle BudgetExceeded => termEqGraph (t1, t2)
    end

  (* ---- Cycle-safe ISO 7.2.1 standard order (termCompare) ---- *)
  (* Order: Var < Float < Int < Rat < Atom < String < Blob < Dict < Compound/List *)

  fun termRank t =
    case t of
      Var _ => 0
    | Float _ => 1
    | Int _ => 2
    | Rat _ => 3
    | Atom _ => 4
    | String _ => 5
    | Blob _ => 6
    | Dict _ => 7
    | List _ => 8
    | Str _ => 8
    | Str1 _ => 8
    | Str2 _ => 8
    | Str3 _ => 8

  fun gnodeRank gn =
    case gn of
      GVar _ => 0
    | GFloat _ => 1
    | GInt _ => 2
    | GRat _ => 3
    | GAtom _ => 4
    | GString _ => 5
    | GBlob _ => 6
    | GDict _ => 7
    | GList _ => 8
    | GStr _ => 8

  fun cmpAtoms (st : state, a1 : int, a2 : int) : order =
    if a1 = a2 then EQUAL
    else String.compare (atomName (#atoms st, a1), atomName (#atoms st, a2))

  fun cmpRats ((p1, q1), (p2, q2)) : order =
    IntInf.compare (IntInf.* (p1, q2), IntInf.* (p2, q1))

  fun termCompareGraph (st : state, t1 : term, t2 : term) : order =
    let
      val (nodes, _, n1, n2) = extractGraph (SOME st, t1, t2)
      val buckets = Array.array (128, [])
      fun pairKey (u, v) = Word.xorb (Word.* (Word.fromInt u, 0w2654435761), Word.fromInt v)
      fun seen (u, v) =
        let
          val idx = bucketIndex (pairKey (u, v), 128)
          fun find [] = false
            | find ((x, y) :: rest) = (x = u andalso y = v) orelse find rest
        in
          if find (Array.sub (buckets, idx)) then true
          else (Array.update (buckets, idx, (u, v) :: Array.sub (buckets, idx)); false)
        end
      fun cmpCompound (a1, ar1, args1, a2, ar2, args2) =
        case Int.compare (ar1, ar2) of
          EQUAL =>
            (case cmpAtoms (st, a1, a2) of
               EQUAL =>
                 let
                   fun loop i =
                     if i >= ar1 then EQUAL
                     else
                       case cmpNode (args1 i, args2 i) of
                         EQUAL => loop (i + 1)
                       | ord => ord
                 in loop 0 end
             | ord => ord)
        | ord => ord
      and cmpNode (u, v) =
        if u = v then EQUAL
        else if seen (u, v) then EQUAL
        else
          let
            val gu = Array.sub (nodes, u)
            val gv = Array.sub (nodes, v)
          in
            case Int.compare (gnodeRank gu, gnodeRank gv) of
              LESS => LESS
            | GREATER => GREATER
            | EQUAL =>
                (case (gu, gv) of
                   (GVar (_, vid1, _, _), GVar (_, vid2, _, _)) => Int.compare (vid1, vid2)
                 | (GFloat x, GFloat y) => floatCompare (x, y)
                 | (GInt x, GInt y) => IntInf.compare (x, y)
                 | (GRat x, GRat y) => cmpRats (x, y)
                 | (GAtom x, GAtom y) => cmpAtoms (st, x, y)
                 | (GString x, GString y) => String.compare (x, y)
                 | (GBlob (k1, h1), GBlob (k2, h2)) =>
                     (case Int.compare (k1, k2) of
                        EQUAL => Int.compare (h1, h2)
                      | ord => ord)
                 | (GDict (tg1, kvs1), GDict (tg2, kvs2)) =>
                     (case cmpNode (tg1, tg2) of
                        EQUAL =>
                          (case Int.compare (Vector.length kvs1, Vector.length kvs2) of
                             EQUAL =>
                               let
                                 val len = Vector.length kvs1
                                 fun loop i =
                                   if i >= len then EQUAL
                                   else
                                     let
                                       val (k1, u1) = Vector.sub (kvs1, i)
                                       val (k2, u2) = Vector.sub (kvs2, i)
                                     in
                                       case cmpAtoms (st, k1, k2) of
                                         EQUAL =>
                                           (case cmpNode (u1, u2) of
                                              EQUAL => loop (i + 1)
                                            | ord => ord)
                                       | ord => ord
                                     end
                               in loop 0 end
                           | ord => ord)
                      | ord => ord)
                 | (GList (h1, tl1), GList (h2, tl2)) =>
                     (case cmpNode (h1, h2) of
                        EQUAL => cmpNode (tl1, tl2)
                      | ord => ord)
                 | (GList (h1, tl1), GStr (f2, v2)) =>
                     let val (a2, ar2) = functorInfo (#functors st, f2)
                     in cmpCompound (atomCons, 2, fn 0 => h1 | _ => tl1,
                                     a2, ar2, fn i => Vector.sub (v2, i)) end
                 | (GStr (f1, v1), GList (h2, tl2)) =>
                     let val (a1, ar1) = functorInfo (#functors st, f1)
                     in cmpCompound (a1, ar1, fn i => Vector.sub (v1, i),
                                     atomCons, 2, fn 0 => h2 | _ => tl2) end
                 | (GStr (f1, v1), GStr (f2, v2)) =>
                     let
                       val (a1, ar1) = functorInfo (#functors st, f1)
                       val (a2, ar2) = functorInfo (#functors st, f2)
                     in cmpCompound (a1, ar1, fn i => Vector.sub (v1, i),
                                     a2, ar2, fn i => Vector.sub (v2, i)) end
                 | _ => EQUAL)
          end
    in
      cmpNode (n1, n2)
    end

  fun termCompare (st : state) (t1 : term, t2 : term) : order =
    let
      exception BudgetExceeded
      fun compoundView t =
        case t of
          List (h, tl) => SOME (atomCons, 2, fn 0 => h | _ => tl)
        | Str1 (f, a) =>
            let val (aid, _) = functorInfo (#functors st, f)
            in SOME (aid, 1, fn _ => a) end
        | Str2 (f, a, b) =>
            let val (aid, _) = functorInfo (#functors st, f)
            in SOME (aid, 2, fn 0 => a | _ => b) end
        | Str3 (f, a, b, c) =>
            let val (aid, _) = functorInfo (#functors st, f)
            in SOME (aid, 3, fn 0 => a | 1 => b | _ => c) end
        | Str (f, v) =>
            let val (aid, ar) = functorInfo (#functors st, f)
            in SOME (aid, ar, fn i => Vector.sub (v, i)) end
        | _ => NONE
      fun cmpCompound (budget, a1, ar1, args1, a2, ar2, args2) =
        case Int.compare (ar1, ar2) of
          EQUAL =>
            (case cmpAtoms (st, a1, a2) of
               EQUAL =>
                 let
                   fun loop i =
                     if i >= ar1 then EQUAL
                     else
                       case go (budget - 1, args1 i, args2 i) of
                         EQUAL => loop (i + 1)
                       | ord => ord
                 in loop 0 end
             | ord => ord)
        | ord => ord
      and go (budget, a, b) =
        if budget <= 0 then raise BudgetExceeded
        else
          let
            val da = deref a
            val db = deref b
          in
            case Int.compare (termRank da, termRank db) of
              LESS => LESS
            | GREATER => GREATER
            | EQUAL =>
                (case (da, db) of
                   (Var (ref (Unbound (vid1, _, _))), Var (ref (Unbound (vid2, _, _)))) =>
                     Int.compare (vid1, vid2)
                 | (Float x, Float y) => floatCompare (x, y)
                 | (Int x, Int y) => IntInf.compare (x, y)
                 | (Rat x, Rat y) => cmpRats (x, y)
                 | (Atom x, Atom y) => cmpAtoms (st, x, y)
                 | (String x, String y) => String.compare (x, y)
                 | (Blob (k1, h1), Blob (k2, h2)) =>
                     (case Int.compare (k1, k2) of
                        EQUAL => Int.compare (h1, h2)
                      | ord => ord)
                 | (Dict (tg1, kvsRef1), Dict (tg2, kvsRef2)) =>
                     let
                       val kvs1 = !kvsRef1
                       val kvs2 = !kvsRef2
                     in
                       case go (budget - 1, tg1, tg2) of
                         EQUAL =>
                           (case Int.compare (Vector.length kvs1, Vector.length kvs2) of
                              EQUAL =>
                                let
                                  val len = Vector.length kvs1
                                  fun loop i =
                                    if i >= len then EQUAL
                                    else
                                      let
                                        val (k1, u1) = Vector.sub (kvs1, i)
                                        val (k2, u2) = Vector.sub (kvs2, i)
                                      in
                                        case cmpAtoms (st, k1, k2) of
                                          EQUAL =>
                                            (case go (budget - 1, u1, u2) of
                                               EQUAL => loop (i + 1)
                                             | ord => ord)
                                        | ord => ord
                                      end
                                in loop 0 end
                            | ord => ord)
                       | ord => ord
                     end
                 | (List (h1, tl1), List (h2, tl2)) =>
                     (case go (budget - 1, h1, h2) of
                        EQUAL => go (budget - 1, tl1, tl2)
                      | ord => ord)
                 | (Str1 (f1, a1), Str1 (f2, a2)) =>
                     if f1 = f2 then go (budget - 1, a1, a2)
                     else
                       let
                         val (aid1, _) = functorInfo (#functors st, f1)
                         val (aid2, _) = functorInfo (#functors st, f2)
                       in
                         case cmpAtoms (st, aid1, aid2) of
                           EQUAL => go (budget - 1, a1, a2)
                         | ord => ord
                       end
                 | (Str2 (f1, a1, b1), Str2 (f2, a2, b2)) =>
                     if f1 = f2 then
                       (case go (budget - 1, a1, a2) of
                          EQUAL => go (budget - 1, b1, b2)
                        | ord => ord)
                     else
                       let
                         val (aid1, _) = functorInfo (#functors st, f1)
                         val (aid2, _) = functorInfo (#functors st, f2)
                       in
                         case cmpAtoms (st, aid1, aid2) of
                           EQUAL =>
                             (case go (budget - 1, a1, a2) of
                                EQUAL => go (budget - 1, b1, b2)
                              | ord => ord)
                         | ord => ord
                       end
                 | (Str3 (f1, a1, b1, c1), Str3 (f2, a2, b2, c2)) =>
                     if f1 = f2 then
                       (case go (budget - 1, a1, a2) of
                          EQUAL =>
                            (case go (budget - 1, b1, b2) of
                               EQUAL => go (budget - 1, c1, c2)
                             | ord => ord)
                        | ord => ord)
                     else
                       let
                         val (aid1, _) = functorInfo (#functors st, f1)
                         val (aid2, _) = functorInfo (#functors st, f2)
                       in
                         case cmpAtoms (st, aid1, aid2) of
                           EQUAL =>
                             (case go (budget - 1, a1, a2) of
                                EQUAL =>
                                  (case go (budget - 1, b1, b2) of
                                     EQUAL => go (budget - 1, c1, c2)
                                   | ord => ord)
                              | ord => ord)
                         | ord => ord
                       end
                 | _ =>
                     (case (compoundView da, compoundView db) of
                        (SOME (a1, ar1, g1), SOME (a2, ar2, g2)) =>
                          cmpCompound (budget, a1, ar1, g1, a2, ar2, g2)
                      | _ => EQUAL))
          end
    in
      go (64, t1, t2)
      handle BudgetExceeded => termCompareGraph (st, t1, t2)
    end

  (* ---- Cycle-safe acyclicTerm, ground, termVariables ---- *)

  fun acyclicTerm (root : term) : bool =
    let
      val saved : (binding ref * binding) list ref = ref []
      fun go t =
        case derefLastVar t of
          Var cell =>
            (case !cell of
               Unbound (_, ~1, _) => false  (* gray: cycle *)
             | Unbound (_, ~2, _) => true   (* black: verified acyclic *)
             | Unbound _ => true
             | old as Bound inner =>
                 (saved := (cell, old) :: !saved;
                  cell := Unbound (~1, ~1, AttrNil);
                  if go inner then
                    (cell := Unbound (~2, ~2, AttrNil); true)
                  else false))
        | List (h, tl) => go h andalso go tl
        | Str1 (_, a) => go a
        | Str2 (_, a, b) => go a andalso go b
        | Str3 (_, a, b, c) => go a andalso go b andalso go c
        | Str (_, args) =>
            let
              val len = Vector.length args
              fun loop i = if i >= len then true else go (Vector.sub (args, i)) andalso loop (i + 1)
            in loop 0 end
        | Dict (tg, kvsRef) =>
            go tg andalso
            let
              val kvs = !kvsRef
              val len = Vector.length kvs
              fun loop i =
                if i >= len then true
                else go (#2 (Vector.sub (kvs, i))) andalso loop (i + 1)
            in loop 0 end
        | _ => true
      val res = (go root) handle e => (restoreCells (!saved); raise e)
    in
      restoreCells (!saved);
      res
    end

  fun ground (root : term) : bool =
    let
      val saved : (binding ref * binding) list ref = ref []
      fun go t =
        case derefLastVar t of
          Var cell =>
            (case !cell of
               Unbound (_, ~2, _) => true
             | Unbound _ => false
             | old as Bound inner =>
                 (saved := (cell, old) :: !saved;
                  cell := Unbound (~2, ~2, AttrNil);
                  go inner))
        | List (h, tl) => go h andalso go tl
        | Str1 (_, a) => go a
        | Str2 (_, a, b) => go a andalso go b
        | Str3 (_, a, b, c) => go a andalso go b andalso go c
        | Str (_, args) =>
            let
              val len = Vector.length args
              fun loop i = if i >= len then true else go (Vector.sub (args, i)) andalso loop (i + 1)
            in loop 0 end
        | Dict (tg, kvsRef) =>
            go tg andalso
            let
              val kvs = !kvsRef
              val len = Vector.length kvs
              fun loop i =
                if i >= len then true
                else go (#2 (Vector.sub (kvs, i))) andalso loop (i + 1)
            in loop 0 end
        | _ => true
      val res = (go root) handle e => (restoreCells (!saved); raise e)
    in
      restoreCells (!saved);
      res
    end

  fun termVariables (root : term) : term list =
    let
      val saved : (binding ref * binding) list ref = ref []
      val acc : term list ref = ref []
      fun go t =
        case derefLastVar t of
          Var cell =>
            (case !cell of
               Unbound (_, ~2, _) => ()
             | Unbound (_, ~3, _) => ()
             | old as Unbound _ =>
                 (saved := (cell, old) :: !saved;
                  cell := Unbound (~3, ~3, AttrNil);
                  acc := Var cell :: !acc)
             | old as Bound inner =>
                 (saved := (cell, old) :: !saved;
                  cell := Unbound (~2, ~2, AttrNil);
                  go inner))
        | List (h, tl) => (go h; go tl)
        | Str1 (_, a) => go a
        | Str2 (_, a, b) => (go a; go b)
        | Str3 (_, a, b, c) => (go a; go b; go c)
        | Str (_, args) => Vector.app go args
        | Dict (tg, kvsRef) => (go tg; Vector.app (fn (_, v) => go v) (!kvsRef))
        | _ => ()
      val () = (go root) handle e => (restoreCells (!saved); raise e)
    in
      restoreCells (!saved);
      List.rev (!acc)
    end

  (* ---- Cycle-safe copyTerm, copyTerms, copyTerm3 ---- *)

  fun copyInternal (st : state, collectAttrs : bool, roots : term list)
      : term list * (term * int * term) list =
    let
      val saved : (binding ref * binding) list ref = ref []
      val copies : term array ref = ref (Array.array (32, Atom 0))
      val used : bool array ref = ref (Array.array (32, false))
      val count : int ref = ref 0
      val attrQueue : (term * attr_entry) list ref = ref []
      fun allocSlot (t : term) : int =
        let
          val id = !count
          val cArr = !copies
          val uArr = !used
          val (cArr', uArr') =
            if id < Array.length cArr then (cArr, uArr)
            else
              let
                val n = Array.length cArr
                val nc = Array.array (n * 2, Atom 0)
                val nu = Array.array (n * 2, false)
                fun cp i =
                  if i >= n then ()
                  else
                    (Array.update (nc, i, Array.sub (cArr, i));
                     Array.update (nu, i, Array.sub (uArr, i));
                     cp (i + 1))
              in
                cp 0;
                copies := nc;
                used := nu;
                (nc, nu)
              end
        in
          Array.update (cArr', id, t);
          Array.update (uArr', id, false);
          count := id + 1;
          id
        end
      fun go t =
        case derefLastVar t of
          Var cell =>
            (case !cell of
               Unbound (idx, ~1, _) =>
                 (Array.update (!used, idx, true);
                  Array.sub (!copies, idx))
             | old as Unbound (_, _, attrs) =>
                 let
                   val fresh = freshVar st
                   val idx = allocSlot fresh
                 in
                   saved := (cell, old) :: !saved;
                   cell := Unbound (idx, ~1, AttrNil);
                   if collectAttrs andalso hasAttrs attrs then
                     attrQueue := (fresh, attrs) :: !attrQueue
                   else ();
                   fresh
                 end
             | old as Bound inner =>
                 let
                   val knotCell = ref (Unbound (~1, 0, AttrNil))
                   val knot = Var knotCell
                   val idx = allocSlot knot
                   val () = saved := (cell, old) :: !saved
                   val () = cell := Unbound (idx, ~1, AttrNil)
                   val inner' = go inner
                 in
                   if Array.sub (!used, idx) then
                     (knotCell := Bound inner';
                      knot)
                   else
                     (Array.update (!copies, idx, inner');
                      inner')
                 end)
        | List (h, tl) => List (go h, go tl)
        | Str1 (fid, a) => Str1 (fid, go a)
        | Str2 (fid, a, b) => Str2 (fid, go a, go b)
        | Str3 (fid, a, b, c) => Str3 (fid, go a, go b, go c)
        | Str (fid, args) => Str (fid, Vector.map go args)
        | Dict (tg, kvsRef) => Dict (go tg, ref (Vector.map (fn (k, v) => (k, go v)) (!kvsRef)))
        | leaf => leaf
      fun drainAttrs (acc : (term * int * term) list) : (term * int * term) list =
        case List.rev (!attrQueue) of
          [] => List.rev acc
        | batch =>
            let
              val () = attrQueue := []
              fun expandAttrs (_, AttrNil, a) = a
                | expandAttrs (v, AttrEntry (m, aval, rest), a) =
                    let val aval' = go aval
                    in expandAttrs (v, rest, (v, m, aval') :: a) end
              val acc' = List.foldl (fn ((v, attrs), a) => expandAttrs (v, attrs, a)) acc batch
            in
              drainAttrs acc'
            end
      val (roots', extracted) =
        (let
           val rs = List.map go roots
           val ex = if collectAttrs then drainAttrs [] else []
         in
           (rs, ex)
         end)
        handle e => (restoreCells (!saved); raise e)
    in
      restoreCells (!saved);
      (roots', extracted)
    end

  fun copyTerm (st : state) (t : term) : term =
    case #1 (copyInternal (st, false, [t])) of
      [t'] => t'
    | _ => raise Match

  fun copyTerms (st : state) (ts : term list) : term list =
    #1 (copyInternal (st, false, ts))

  fun copyTerm3 (st : state) (t : term) : term * (term * int * term) list =
    case copyInternal (st, true, [t]) of
      ([t'], ex) => (t', ex)
    | _ => raise Match

  (* ---- Cycle-safe diagnostic formatter ---- *)

  fun fmtIntInf z =
    if IntInf.< (z, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ z)
    else IntInf.toString z

  fun toString (st : state) (root : term) : string =
    let
      val saved : (binding ref * binding) list ref = ref []
      fun go t =
        case derefLastVar t of
          Var cell =>
            (case !cell of
               Unbound (idx, ~1, _) => "<cycle#" ^ Int.toString idx ^ ">"
             | Unbound (vid, _, AttrNil) => "_V" ^ Int.toString vid
             | Unbound (vid, _, AttrEntry _) => "_V" ^ Int.toString vid ^ "{attr}"
             | old as Bound inner =>
                 let
                   val idx = List.length (!saved)
                   val () = saved := (cell, old) :: !saved
                   val () = cell := Unbound (idx, ~1, AttrNil)
                   val s = go inner
                 in
                   cell := old;
                   s
                 end)
        | Atom a =>
            (atomName (#atoms st, a) handle Subscript => "<atom#" ^ Int.toString a ^ ">")
        | Blob (k, h) => "<blob:" ^ Int.toString k ^ ":" ^ Int.toString h ^ ">"
        | Float f => Real.toString f
        | Int z => fmtIntInf z
        | Rat (p, q) => fmtIntInf p ^ "r" ^ fmtIntInf q
        | String s => "\"" ^ String.toString s ^ "\""
        | List (h, tl) => "[" ^ goList (h, tl) ^ "]"
        | Str1 (fid, a) =>
            let
              val name =
                let val (aid, _) = functorInfo (#functors st, fid)
                in atomName (#atoms st, aid) end
                handle Subscript => "<functor#" ^ Int.toString fid ^ ">"
            in name ^ "(" ^ go a ^ ")" end
        | Str2 (fid, a, b) =>
            let
              val name =
                let val (aid, _) = functorInfo (#functors st, fid)
                in atomName (#atoms st, aid) end
                handle Subscript => "<functor#" ^ Int.toString fid ^ ">"
            in name ^ "(" ^ go a ^ ", " ^ go b ^ ")" end
        | Str3 (fid, a, b, c) =>
            let
              val name =
                let val (aid, _) = functorInfo (#functors st, fid)
                in atomName (#atoms st, aid) end
                handle Subscript => "<functor#" ^ Int.toString fid ^ ">"
            in name ^ "(" ^ go a ^ ", " ^ go b ^ ", " ^ go c ^ ")" end
        | Str (fid, args) =>
            let
              val name =
                let val (a, _) = functorInfo (#functors st, fid)
                in atomName (#atoms st, a) end
                handle Subscript => "<functor#" ^ Int.toString fid ^ ">"
              val argStrs = List.tabulate (Vector.length args, fn i => go (Vector.sub (args, i)))
            in
              name ^ "(" ^ String.concatWith ", " argStrs ^ ")"
            end
        | Dict (tg, kvsRef) =>
            let
              val kvs = !kvsRef
              val pairs =
                List.tabulate (Vector.length kvs, fn i =>
                  let
                    val (k, v) = Vector.sub (kvs, i)
                    val kn = atomName (#atoms st, k) handle Subscript => "#" ^ Int.toString k
                  in
                    kn ^ ":" ^ go v
                  end)
            in
              go tg ^ "{" ^ String.concatWith ", " pairs ^ "}"
            end
      and goList (h, tl) =
        let val hs = go h
        in
          case derefLastVar tl of
            Atom a => if a = atomNil then hs else hs ^ "|" ^ go tl
          | List (h2, tl2) => hs ^ ", " ^ goList (h2, tl2)
          | Var cell =>
              (case !cell of
                 Unbound (_, ~1, _) => hs ^ "|" ^ go tl
               | Unbound _ => hs ^ "|" ^ go tl
               | old as Bound inner =>
                   let
                     val idx = List.length (!saved)
                     val () = saved := (cell, old) :: !saved
                     val () = cell := Unbound (idx, ~1, AttrNil)
                     val res =
                       case inner of
                         Atom a => if a = atomNil then hs else hs ^ "|" ^ go inner
                       | List (h2, tl2) => hs ^ ", " ^ goList (h2, tl2)
                       | _ => hs ^ "|" ^ go inner
                   in
                     cell := old;
                     res
                   end)
          | _ => hs ^ "|" ^ go tl
        end
      val res = (go root) handle e => (restoreCells (!saved); raise e)
    in
      restoreCells (!saved);
      res
    end
end
