(* Internal representation of types for elaboration. *)
structure Types =
struct
  (* A type name (Definition, Section 4.1): a generative stamp with an arity
     and an equality attribute. Names are compared by stamp only. *)
  type tycon = {name : string, stamp : int, arity : int, eq : bool}

  datatype ty =
      TVar of tvar ref
    | TCon of tycon * ty list
    | TRecord of (string * ty) list         (* labels sorted by labelCompare *)
    | TArrow of ty * ty
    | TRelation of {fields : (string * ty) list, fds : (string list * string list) list option}

  and tvar =
      Unbound of {id : int, level : int, kind : kind, eq : bool, ordHash : bool}
    | Bound of ty

  and row_op =
      RowExt of {label : string, fieldTy : ty, out : ty}
    | RowRestrict of {fields : (string * ty) list, out : ty}
    | RowMerge of {right : ty, out : ty}
    | RevExt of {src : ty, label : string, fieldTy : ty}
    | RevRestrict of {src : ty, fields : (string * ty) list}
    | RevMergeRight of {left : ty, out : ty}
    | RevMergeOut of {left : ty, right : ty}

  and kind =
      KPlain
    | KRigid of string                     (* explicit type variable in scope (Section 4.6): unifies with nothing but variables *)
    | KOverload of string list             (* admissible kinds of overloading types (Overload) *)
    | KFlex of (string * ty) list * flexgroup
        (* known fields of a flexible record, and the variables that stand
           for the same record (a generalised one and its instances): when
           one of them learns its full set of labels, all of them do *)
    | KPolyRec of {fields : (string * ty) list, absent : string list, ops : row_op list, group : flexgroup}
        (* generalizable extensible/polymorphic record constraint (--experimental-records) *)

  withtype flexgroup = tvar ref list ref

  (* A type function (Section 4.4): a type name, or an abbreviation whose
     parameters are the ids of generic variables occurring in the body. *)
  datatype tyfcn =
      TName of tycon
    | TAbbrev of int list * ty

  (* A type scheme is a type whose generic variables have level = genericLevel. *)
  type scheme = ty

  val genericLevel = 1000000000

  (* A fresh budget for each top-level declaration, while it is elaborated
     and while it is translated (Translate), whose conversion of the types
     unshares them (docs/plans/type-checker.md). Outside these the backend
     may read types without spending work. *)
  val workLimit = ref 50000000
  val () = CompilerState.cellRoot ("Types.workLimit", workLimit)

  (* Stamp of RelRt.t when --experimental-relations is active and RelRt is in scope. *)
  val relRtStamp : int option ref = ref NONE
  val () = CompilerState.cellRoot ("Types.relRtStamp", relRtStamp)

  (* Whether --experimental-records is active (V7). *)
  val experimentalRecords = ref false
  val () = CompilerState.cellRoot ("Types.experimentalRecords", experimentalRecords)

  (* Type of General.order when available in scope, and user-supplied `order type` overrides. *)
  val orderTy : ty option ref = ref NONE
  val () = CompilerState.cellRoot ("Types.orderTy", orderTy)

  val orderTypes : {cmp : int, hash : int, global : bool} IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Types.orderTypes", orderTypes)
  val workLeft = ref 1000000000
  val () = CompilerState.cellRoot ("Types.workLeft", workLeft)
  val working = ref false
  val () = CompilerState.cellRoot ("Types.working", working)
  val workSpan = ref Source.noSpan
  val () = CompilerState.cellRoot ("Types.workSpan", workSpan)
  val workWhat = ref "type inference"
  val () = CompilerState.cellRoot ("Types.workWhat", workWhat)
  fun startWorkOn (what, sp) = (workWhat := what; workSpan := sp; workLeft := !workLimit; working := true)
  fun startWork sp = startWorkOn ("type inference", sp)
  fun stopWork () = (working := false; workLeft := 1000000000)
  fun step () =
    let val left = !workLeft
    in
      if left = 0 then
        if !working then Error.error (!workSpan, !workWhat ^ " exceeds " ^ Int.toString (!workLimit) ^ " steps")
        else workLeft := 1000000000
      else workLeft := left - 1
    end

  fun sameTycon (a : tycon, b : tycon) = #stamp a = #stamp b

  (* --- builtin type constructors --- *)
  fun mk (name, stamp, arity, eq) : tycon = {name = name, stamp = stamp, arity = arity, eq = eq}
  val intTycon = mk ("int", 1, 0, true)
  val wordTycon = mk ("word", 2, 0, true)
  val realTycon = mk ("real", 3, 0, false)
  val charTycon = mk ("char", 4, 0, true)
  val stringTycon = mk ("string", 5, 0, true)
  val boolTycon = mk ("bool", 6, 0, true)
  val listTycon = mk ("list", 7, 1, true)
  val refTycon = mk ("ref", 8, 1, true)
  val exnTycon = mk ("exn", 9, 0, false)
  val arrayTycon = mk ("array", 10, 1, true)
  val vectorTycon = mk ("vector", 11, 1, true)
  (* Int64.int and Word64.word: 64 bits whatever the width of int and word,
     which are the VM's immediates (63 bits: docs/plans/heap-layout.md, D2).
     The Basis Library names them with `_prim "int64"` and `_prim "word64"`
     in a type; a program has them through its structures alone, by whose
     names a message and the documentation show them. *)
  val int64Tycon = mk ("Int64.int", 12, 0, true)
  val word64Tycon = mk ("Word64.word", 13, 0, true)
  (* The VM's arrays of bytes and of reals (heap-layout M8): what the library
     makes Word8Array, CharArray, RealArray and RealVector of. An array's
     equality is its identity. *)
  val bytearrayTycon = mk ("bytearray", 14, 0, true)
  val realarrayTycon = mk ("realarray", 15, 0, true)
  (* IntInf.int (haskell98 M31, D20 D): an immediate where the number fits
     the VM's 63 bits, and otherwise a sign and a magnitude in the heap,
     which the primitives intinf_add and the others take apart. The Basis
     Library names it with `_prim "intinf"`; the compiler knows nothing of
     it but its name, so a value of it is of no representation it trusts
     (Lower.repOfTy) and `=` of two is poly_eq. *)
  val intinfTycon = mk ("IntInf.int", 16, 0, true)

  (* A suspension of a lazy front end (docs/ir.md, Suspensions;
     docs/plans/language/haskell98.md, D3): a value of type t, or what
     evaluates to one when it is forced (thunk_force). No datatype, so that
     Lower gives it no representation (RAny) and tier 2 keeps every test on
     it. A program of SML names it `t _prim "susp"`, with --allow-prim, and
     has no value of it but through the primitives. *)
  val suspTycon = mk ("susp", 17, 1, false)

  val builtinTycons =
    [intTycon, wordTycon, realTycon, charTycon, stringTycon, boolTycon, listTycon, refTycon,
     exnTycon, arrayTycon, vectorTycon, int64Tycon, word64Tycon, bytearrayTycon, realarrayTycon,
     intinfTycon, suspTycon]

  val intTy = TCon (intTycon, [])
  val wordTy = TCon (wordTycon, [])
  val int64Ty = TCon (int64Tycon, [])
  val word64Ty = TCon (word64Tycon, [])
  val realTy = TCon (realTycon, [])
  val charTy = TCon (charTycon, [])
  val stringTy = TCon (stringTycon, [])
  val boolTy = TCon (boolTycon, [])
  val exnTy = TCon (exnTycon, [])
  val unitTy = TRecord []
  fun listTy t = TCon (listTycon, [t])
  fun refTy t = TCon (refTycon, [t])
  fun arrayTy t = TCon (arrayTycon, [t])
  fun vectorTy t = TCon (vectorTycon, [t])

  val tyconCounter = ref 100
  val () = CompilerState.cellRoot ("Types.tyconCounter", tyconCounter)
  val () = Pass.counter tyconCounter
  fun freshTycon (name, arity, eq) : tycon =
    let val s = !tyconCounter in tyconCounter := s + 1; mk (name, s, arity, eq) end

  (* The same name with another equality attribute. *)
  fun withEq (c : tycon, eq) : tycon = mk (#name c, #stamp c, #arity c, eq)

  val tvarCounter = ref 0
  val () = CompilerState.cellRoot ("Types.tvarCounter", tvarCounter)
  val () = Pass.counter tvarCounter
  fun freshTvarFull (level, kind, eq, ordHash) =
    let val id = !tvarCounter
    in tvarCounter := id + 1; TVar (ref (Unbound {id = id, level = level, kind = kind, eq = eq, ordHash = ordHash})) end
  fun freshTvar (level, kind, eq) = freshTvarFull (level, kind, eq, false)
  fun fresh level = freshTvar (level, KPlain, false)

  (* A new flexible record variable, alone in its group. *)
  fun freshFlex (level, fields, eq) : ty =
    let
      val group : flexgroup = ref []
      val t = freshTvar (level, KFlex (fields, group), eq)
    in
      (case t of TVar r => group := [r] | _ => ());
      t
    end

  (* A flexible record variable linked to the group of another one. *)
  fun freshFlexIn (level, fields, eq, group : flexgroup) : ty =
    let val t = freshTvar (level, KFlex (fields, group), eq)
    in (case t of TVar r => group := r :: !group | _ => ()); t end

  (* A new polymorphic record variable, alone in its group. *)
  fun freshPolyRec (level, fields, absent, ops, eq, ordHash) : ty =
    let
      val group : flexgroup = ref []
      val t = freshTvarFull (level, KPolyRec {fields = fields, absent = absent, ops = ops, group = group}, eq, ordHash)
    in
      (case t of TVar r => group := [r] | _ => ());
      t
    end

  fun freshPolyRecIn (level, fields, absent, ops, eq, ordHash, group : flexgroup) : ty =
    let val t = freshTvarFull (level, KPolyRec {fields = fields, absent = absent, ops = ops, group = group}, eq, ordHash)
    in (case t of TVar r => group := r :: !group | _ => ()); t end

  (* --- record labels --- *)
  fun isNumericLabel s =
    String.size s > 0 andalso String.sub (s, 0) <> #"0" andalso List.all Char.isDigit (String.explode s)

  fun labelCompare (a, b) =
    case (isNumericLabel a, isNumericLabel b) of
      (true, true) =>
        if String.size a <> String.size b then Int.compare (String.size a, String.size b)
        else String.compare (a, b)
    | (true, false) => LESS
    | (false, true) => GREATER
    | (false, false) => String.compare (a, b)

  fun sortFields (fields : (string * 'a) list) =
    let
      fun ins (f, []) = [f]
        | ins (f as (l, _), (g as (l', _)) :: rest) =
          if labelCompare (l, l') = GREATER then g :: ins (f, rest) else f :: g :: rest
    in List.foldl ins [] fields end

  fun insertLabel (l : string, []) = [l]
    | insertLabel (l, g :: rest) =
      (case labelCompare (l, g) of
         LESS => l :: g :: rest
       | EQUAL => g :: rest
       | GREATER => g :: insertLabel (l, rest))

  fun sortLabels (ls : string list) : string list =
    List.foldl insertLabel [] ls

  fun mergeLabels (a : string list, b : string list) : string list =
    List.foldl insertLabel a b

  (* --- the tags of a datatype's constructors --- *)
  (* The constructors of a datatype are numbered by their names sorted
     (docs/plans/functors-units.md, D4), but for the two sets of names
     whose order the runtime's C knows, nil and :: and LESS, EQUAL and
     GREATER, which keep their declarations' (docs/ir.md, Tags by name): a
     rule on names alone, never on a type's identity, so that a
     specification and the datatype that matches it number alike. A
     datatype of more constructors than an object's header tells apart
     numbers those with an argument first, then the nullary ones, each by
     their names (big-adts D10): a rule on names and arities, which a
     specification gives as its datatype does. *)

  (* The largest tag of a constructor with an argument, which its object's
     header holds in 16 bits, and of a nullary one, an immediate, which the
     loaders take below 2^30 (runtime/value.h, TAG_BOXED_MAX and
     TAG_IMM_MAX): 2^30 - 1, which a 31-bit int holds *)
  val maxBoxedTag = 65535
  val maxImmediateTag = 1073741823

  (* xs sorted by less, by a merge sort: stable (of two neither of which is
     less than the other, the first stays first, as an insertion after its
     equals keeps it), in n log n steps, each loop a tail call. What sorts a
     datatype's constructors, by name or by tag, so that a datatype of N
     costs N log N and not N^2 (docs/plans/performance/big-adts.md) *)
  fun sortBy (less : 'a * 'a -> bool) (xs : 'a list) : 'a list =
    let
      fun merge (x :: xs, y :: ys, acc) =
            if less (y, x) then merge (x :: xs, ys, y :: acc) else merge (xs, y :: ys, x :: acc)
        | merge (xs, [], acc) = List.revAppend (acc, xs)
        | merge ([], ys, acc) = List.revAppend (acc, ys)
      (* the runs merged two by two, in their order *)
      fun pairs (a :: b :: rest, acc) = pairs (rest, merge (a, b, []) :: acc)
        | pairs ([a], acc) = List.rev (a :: acc)
        | pairs ([], acc) = List.rev acc
      fun all [] = []
        | all [l] = l
        | all ls = all (pairs (ls, []))
    in all (List.map (fn x => [x]) xs) end

  (* the names of a datatype's constructors, given in their declaration's
     order, in the order of their tags *)
  fun tagNames (names : string list) : string list =
    let
      fun exactly set = List.length set = List.length names andalso List.all (fn n => List.exists (fn m => m = n) names) set
    in
      if exactly ["nil", "::"] then ["nil", "::"]
      else if exactly ["LESS", "EQUAL", "GREATER"] then ["LESS", "EQUAL", "GREATER"]
      else sortBy String.< names
    end
  (* the names of a datatype's constructors, given in their declaration's
     order each with whether it has an argument, in the order of their
     tags: tagNames' where there are at most 65,536, else those with an
     argument first, then the nullary ones, each by name *)
  fun tagNamesWith (cons : (string * bool) list) : string list =
    if List.length cons <= maxBoxedTag + 1 then tagNames (List.map #1 cons)
    else
      let val (boxed, nullary) = List.partition #2 cons
      in sortBy String.< (List.map #1 boxed) @ sortBy String.< (List.map #1 nullary) end
  (* the tag of a constructor among names, the order tagNames gives *)
  fun tagIn (names : string list, c : string) : int =
    let fun go (_, []) = 0 | go (i, n :: rest) = if n = c then i else go (i + 1, rest)
    in go (0, names) end
  (* the list's: nil and :: *)
  fun listTagNames () = tagNames ["nil", "::"]
  fun nilTag () = tagIn (listTagNames (), "nil")
  fun consTag () = tagIn (listTagNames (), "::")

  fun tupleTy tys =
    TRecord (ListPair.zip (List.tabulate (List.length tys, fn i => Int.toString (i + 1)), tys))

  fun isTuple fields =
    let fun go (_, []) = true
          | go (i, (l, _) :: rest) = l = Int.toString i andalso go (i + 1, rest)
    in List.length fields >= 2 andalso go (1, fields) end

  (* Index of a label in a sorted field list. *)
  fun labelIndex (fields : (string * 'a) list, lab) =
    let fun go (_, []) = NONE
          | go (i, (l, _) :: rest) = if l = lab then SOME i else go (i + 1, rest)
    in go (0, fields) end

  (* --- resolving variable links --- *)
  (* The type a variable stands for. A chain of variables is shortened to
     one link on the way; one link is left as it is, since writing it again
     would allocate. *)
  fun prune (t as TVar r) =
      (step (); case !r of
         Bound (t' as TVar _) => let val t'' = prune t' in r := Bound t''; t'' end
       | Bound t' => t'
       | _ => t)
    | prune t = (step (); t)

  (* Names generated inside a let cannot occur in its result or in a type
     shared with its surrounding environment, including flexible records. *)
  fun noEscape (first : int, sp : Source.span, t : ty) : unit =
    let
      val seen : tvar ref list ref = ref []
      fun go t =
        case prune t of
          TVar (r as ref (Unbound {kind = KFlex (fields, _), ...})) =>
            if List.exists (fn r' => r' = r) (!seen) then ()
            else (seen := r :: !seen; List.app (fn (_, a) => go a) fields)
        | TVar (r as ref (Unbound {kind = KPolyRec {fields, ops, ...}, ...})) =>
            if List.exists (fn r' => r' = r) (!seen) then ()
            else
              (seen := r :: !seen;
               List.app (fn (_, a) => go a) fields;
               List.app (fn RowExt {fieldTy, out, ...} => (go fieldTy; go out)
                          | RowRestrict {fields = rfs, out} => (List.app (fn (_, a) => go a) rfs; go out)
                          | RowMerge {right, out} => (go right; go out)
                          | RevExt {fieldTy, ...} => go fieldTy
                          | RevRestrict {fields = rfs, ...} => List.app (fn (_, a) => go a) rfs
                          | RevMergeRight _ => ()
                          | RevMergeOut _ => ()) ops)
        | TVar _ => ()
        | TCon (c, args) =>
            if #stamp c >= first then Error.error (sp, "local datatype escapes its scope: " ^ #name c)
            else List.app go args
        | TRecord fields => List.app (fn (_, a) => go a) fields
        | TRelation {fields, ...} => List.app (fn (_, a) => go a) fields
        | TArrow (a, b) => (go a; go b)
    in go t end

  (* Fully dereference (for the backend). *)
  fun resolve t =
    case prune t of
      TVar r => TVar r
    | TCon (c, args) => TCon (c, List.map resolve args)
    | TRecord fs => TRecord (List.map (fn (l, t) => (l, resolve t)) fs)
    | TRelation {fields, fds} => TRelation {fields = List.map (fn (l, t) => (l, resolve t)) fields, fds = fds}
    | TArrow (a, b) => TArrow (resolve a, resolve b)

  (* --- type functions --- *)
  fun fcnArity (TName c) = #arity c
    | fcnArity (TAbbrev (params, _)) = List.length params

  (* Substitute parameter variables (by id) in a type abbreviation body. *)
  fun substitute (params : int list, args : ty list, body : ty) : ty =
    let
      val pairs = ListPair.zip (params, args)
      fun copy t =
        case prune t of
          t as TVar r =>
            (case !r of
               Unbound {id, ...} =>
                 (case List.find (fn (i, _) => i = id) pairs of SOME (_, a) => a | NONE => t)
             | Bound _ => t)
        | TCon (c, args) => TCon (c, List.map copy args)
        | TRecord fields => TRecord (List.map (fn (l, a) => (l, copy a)) fields)
        | TRelation {fields, fds} => TRelation {fields = List.map (fn (l, a) => (l, copy a)) fields, fds = fds}
        | TArrow (a, b) => TArrow (copy a, copy b)
    in copy body end

  fun applyFcn (TName c, args) = TCon (c, args)
    | applyFcn (TAbbrev (params, body), args) = substitute (params, args, body)

  (* The type name a type function is eta-equivalent to, if any. *)
  fun fcnIsName (TName c) = SOME c
    | fcnIsName (TAbbrev (params, body)) =
      (case prune body of
         TCon (c, args) =>
           let
             fun isParam (p, a) = case prune a of TVar (ref (Unbound {id, ...})) => id = p | _ => false
           in
             if List.length args = List.length params andalso ListPair.all isParam (params, args) then SOME c
             else NONE
           end
       | _ => NONE)

  (* A realisation (Section 5.6) maps type names, by stamp, to type functions. *)
  type realisation = tyfcn IntMap.map

  (* A realisation keeps what it does not change: `changes` counts what
     the realisations made (it only grows, and wraps round), and a node
     none of whose parts changed is given back as it was, with what it
     shares; where a realisation changes nothing, nothing is allocated. *)
  val changes = ref 0w0
  val () = CompilerState.cellRoot ("Types.changes", changes)
  fun changed () = changes := !changes + 0w1

  fun realize (phi : realisation, t : ty) : ty =
    if IntMap.isEmpty phi then t
    else
    let
      type memo_entry = {origR : tvar ref, newR : tvar ref, done : bool ref, realized : bool ref, inCycle : bool ref}
      val memo : memo_entry list ref = ref []
      val pending : (memo_entry * memo_entry list * (unit -> unit)) list ref = ref []
      val tick = ref 0
      fun bump () = tick := !tick + 1
      val curDeps : memo_entry list ref = ref []
      fun addDep (e : memo_entry) =
        if List.exists (fn e0 => #origR e0 = #origR e) (!curDeps) then ()
        else curDeps := e :: !curDeps
      fun findMemo r = List.find (fn e => #origR e = r) (!memo)
      val n0 = !changes
      fun go t =
        (case prune t of
           t' as TVar r =>
             (case findMemo r of
                SOME (e as {newR, done, realized, inCycle, ...}) =>
                  if not (!done) then (inCycle := true; addDep e; bump (); TVar newR)
                  else if !realized orelse !inCycle then (addDep e; bump (); TVar newR)
                  else t'
              | NONE =>
                  (case !r of
                     Unbound {id, level, kind = KFlex (fields, _), eq, ordHash} =>
                       let
                         val r' = ref (Bound t')
                         val e : memo_entry = {origR = r, newR = r', done = ref false, realized = ref false, inCycle = ref false}
                         val () = memo := e :: !memo
                         val k = !tick
                         val nc = !changes
                         val savedDeps = !curDeps
                         val () = curDeps := []
                         val fields' = goFields fields
                         val deps = !curDeps
                         val () = curDeps := savedDeps
                         val () = #done e := true
                         fun materialize () =
                           let val g' : flexgroup = ref [r']
                           in
                             r' := Unbound {id = id, level = level, kind = KFlex (fields', g'), eq = eq, ordHash = ordHash};
                             #realized e := true
                           end
                       in
                         if !tick = k then t'
                         else if !changes <> nc then (materialize (); addDep e; TVar r')
                         else (#inCycle e := true; pending := (e, deps, materialize) :: !pending; addDep e; TVar r')
                       end
                   | Unbound {id, level, kind = KPolyRec {fields, absent, ops, ...}, eq, ordHash} =>
                       let
                         val r' = ref (Bound t')
                         val e : memo_entry = {origR = r, newR = r', done = ref false, realized = ref false, inCycle = ref false}
                         val () = memo := e :: !memo
                         val k = !tick
                         val nc = !changes
                         val savedDeps = !curDeps
                         val () = curDeps := []
                         val fields' = goFields fields
                         val ops' = List.map goOp ops
                         val deps = !curDeps
                         val () = curDeps := savedDeps
                         val () = #done e := true
                         fun materialize () =
                           let val g' : flexgroup = ref [r']
                           in
                             r' := Unbound {id = id, level = level,
                                            kind = KPolyRec {fields = fields', absent = absent, ops = ops', group = g'},
                                            eq = eq, ordHash = ordHash};
                             #realized e := true
                           end
                       in
                         if !tick = k then t'
                         else if !changes <> nc then (materialize (); addDep e; TVar r')
                         else (#inCycle e := true; pending := (e, deps, materialize) :: !pending; addDep e; TVar r')
                       end
                   | _ => t'))
         | t' as TCon (c, args) =>
             let
               val k = !tick
               val args' = goList args
             in
               case IntMap.find (phi, #stamp c) of
                 SOME f => (changed (); bump (); applyFcn (f, args'))
               | NONE => if !tick = k then t' else TCon (c, args')
             end
         | t' as TRecord fields =>
             let
               val k = !tick
               val fields' = goFields fields
             in if !tick = k then t' else TRecord fields' end
         | t' as TRelation {fields, fds} =>
             let
               val k = !tick
               val fields' = goFields fields
             in if !tick = k then t' else TRelation {fields = fields', fds = fds} end
         | t' as TArrow (a, b) =>
             let
               val k = !tick
               val a' = go a
               val b' = go b
             in if !tick = k then t' else TArrow (a', b') end)
      and goList l =
        case l of
          [] => l
        | a :: rest =>
            let
              val k = !tick
              val a' = go a
              val rest' = goList rest
            in if !tick = k then l else a' :: rest' end
      and goFields l =
        case l of
          [] => l
        | (lab, a) :: rest =>
            let
              val k = !tick
              val a' = go a
              val rest' = goFields rest
            in if !tick = k then l else (lab, a') :: rest' end
      and goOp opk =
        case opk of
          RowExt {label, fieldTy, out} => RowExt {label = label, fieldTy = go fieldTy, out = go out}
        | RowRestrict {fields, out} => RowRestrict {fields = goFields fields, out = go out}
        | RowMerge {right, out} => RowMerge {right = go right, out = go out}
        | RevExt {src, label, fieldTy} => RevExt {src = go src, label = label, fieldTy = go fieldTy}
        | RevRestrict {src, fields} => RevRestrict {src = go src, fields = goFields fields}
        | RevMergeRight {left, out} => RevMergeRight {left = go left, out = go out}
        | RevMergeOut {left, right} => RevMergeOut {left = go left, right = go right}
      val res = go t
      fun settle () =
        let
          val flipped = ref false
          val () = List.app (fn (e, deps, mat) =>
            if not (!(#realized e)) andalso List.exists (fn d => !(#realized d)) deps then
              (mat (); flipped := true)
            else ()) (!pending)
        in if !flipped then settle () else () end
      val () = settle ()
    in
      if !changes = n0 then t else res
    end

  fun realizeFcn (phi : realisation, f : tyfcn) : tyfcn =
    case f of
      TName c => (case IntMap.find (phi, #stamp c) of SOME f' => (changed (); f') | NONE => f)
    | TAbbrev (params, body) =>
        let
          val n = !changes
          val body' = realize (phi, body)
        in if !changes = n then f else TAbbrev (params, body') end

  (* --- equality (Section 4.4) --- *)
  (* Does a type admit equality? Type variables count as admitting it: for
     type functions their parameters are assumed to, and for unification
     variables the equality attribute is enforced when they are bound. *)
  fun admitsEq (t : ty) : bool =
    case prune t of
      TVar _ => true
    | TCon (c, args) =>
        sameTycon (c, refTycon) orelse sameTycon (c, arrayTycon)
        orelse (#eq c andalso List.all admitsEq args)
    | TRecord fields => List.all (fn (_, a) => admitsEq a) fields
    | TRelation {fields, ...} => List.all (fn (_, a) => admitsEq a) fields
    | TArrow _ => false

  fun fcnAdmitsEq (TName c) = #eq c
    | fcnAdmitsEq (TAbbrev (_, body)) = admitsEq body

  (* Structural equality of two (pruned) types. *)
  fun equalTy (t1 : ty, t2 : ty) : bool =
    case (prune t1, prune t2) of
      (TVar r1, TVar r2) => r1 = r2
    | (TCon (c1, a1), TCon (c2, a2)) =>
        sameTycon (c1, c2) andalso List.length a1 = List.length a2 andalso ListPair.all equalTy (a1, a2)
    | (TRecord f1, TRecord f2) =>
        List.length f1 = List.length f2
        andalso ListPair.all (fn ((l1, a), (l2, b)) => l1 = l2 andalso equalTy (a, b)) (f1, f2)
    | (TRelation {fields = f1, fds = fd1}, TRelation {fields = f2, fds = fd2}) =>
        List.length f1 = List.length f2
        andalso ListPair.all (fn ((l1, a), (l2, b)) => l1 = l2 andalso equalTy (a, b)) (f1, f2)
        andalso (case (fd1, fd2) of
                   (NONE, NONE) => true
                 | (SOME a, SOME b) => FdSet.equivalent (a, b)
                 | _ => false)
    | (TArrow (a1, b1), TArrow (a2, b2)) => equalTy (a1, a2) andalso equalTy (b1, b2)
    | _ => false

  (* Equality of type functions: apply both to the same fresh names. *)
  fun fcnEqual (f1 : tyfcn, f2 : tyfcn) : bool =
    fcnArity f1 = fcnArity f2
    andalso
    let val args = List.tabulate (fcnArity f1, fn _ => TCon (freshTycon ("?", 0, true), []))
    in equalTy (applyFcn (f1, args), applyFcn (f2, args)) end

  (* --- pretty printing --- *)
  (* Printer state shared by the types of one message: type variable names,
     and the type names seen so far (distinct names that share a name are
     told apart by the order they are shown in, which a stamp, a number of the
     session, would not say alike from one session to the next). *)
  type printer = {names : (int * string) list ref, tycons : (string * int) list ref}
  fun newPrinter () : printer = {names = ref [], tycons = ref []}
  (* a type name as a printer shows it, the second of its name name/2 *)
  fun distinctName (shown : (string * int) list ref, name : string, stamp : int) : string =
    let
      val same = List.filter (fn (n, _) => n = name) (!shown)
      fun place ([], _) = NONE
        | place ((_, s) :: rest, k) = if s = stamp then SOME k else place (rest, k - 1)
      val k = case place (same, List.length same) of
                SOME k => k
              | NONE => (shown := (name, stamp) :: !shown; List.length same + 1)
    in if k = 1 then name else name ^ "/" ^ Int.toString k end

  (* nameOf: the name the caller has for a type, such as the path that reaches
     it; where it has none, the name the type was declared under, and a number
     when another type of that name was shown already. *)
  fun toStringNamed (nameOf : tycon -> string option, {names, tycons} : printer) t =
    let
      fun tcName (c : tycon) =
        case nameOf c of
          SOME n => n
        | NONE => distinctName (tycons, #name c, #stamp c)
      fun tvName (id, eq) =
        case List.find (fn (i, _) => i = id) (!names) of
          SOME (_, s) => s
        | NONE =>
          let
            val k = List.length (!names)
            val base = if k < 26 then String.str (Char.chr (Char.ord #"a" + k))
                       else "t" ^ Int.toString k
            val s = (if eq then "''" else "'") ^ base
          in names := (id, s) :: !names; s end
      fun paren (b, s) = if b then "(" ^ s ^ ")" else s
      (* prec: 0 = top, 1 = arrow domain, 2 = tuple operand, 3 = tycon argument *)
      val visiting : int list ref = ref []
      fun go (prec, t) =
        case prune t of
          TVar r =>
            (case !r of
               Unbound {id, kind = KPlain, eq, ...} => tvName (id, eq)
             | Unbound {kind = KRigid name, ...} => name
             | Unbound {id, kind = KOverload kinds, ...} =>
                 (* the type it defaults to, which is what `1` and `x + y` mean to the reader *)
                 if List.exists (fn k => k = "int") kinds then "int"
                 else if List.exists (fn k => k = "real") kinds then "real"
                 else (case kinds of k :: _ => k | [] => tvName (id, false))
             | Unbound {kind = KFlex (fields, _), ...} =>
                 "{" ^ String.concatWith ", " (List.map (fn (l, t) => l ^ " : " ^ go (0, t)) fields) ^ ", ...}"
             | Unbound {id, kind = KPolyRec {fields, absent, ...}, eq, ...} =>
                 if List.exists (fn i => i = id) (!visiting) then tvName (id, eq)
                 else
                   let
                     val () = visiting := id :: !visiting
                     val fStr = String.concatWith ", " (List.map (fn (l, ft) => l ^ " : " ^ go (0, ft)) fields)
                     val aStr =
                       case absent of
                         [] => ""
                       | _ => (if fStr = "" then "" else ", ") ^ "\\ {" ^ String.concatWith ", " absent ^ "}"
                   in
                     visiting := List.filter (fn i => i <> id) (!visiting);
                     tvName (id, eq) ^ " # {" ^ fStr ^ aStr ^ "}"
                   end
             | Bound _ => "?")
        | TCon (c, []) => tcName c
        | TCon (c, [a]) => go (3, a) ^ " " ^ tcName c
        | TCon (c, args) => "(" ^ String.concatWith ", " (List.map (fn a => go (0, a)) args) ^ ") " ^ tcName c
        | TRecord [] => "unit"
        | TRecord fields =>
            if isTuple fields then
              paren (prec >= 2, String.concatWith " * " (List.map (fn (_, t) => go (2, t)) fields))
            else "{" ^ String.concatWith ", " (List.map (fn (l, t) => l ^ " : " ^ go (0, t)) fields) ^ "}"
        | TRelation {fields, fds} =>
            let
              val rowStr = "{" ^ String.concatWith ", " (List.map (fn (l, t) => l ^ " : " ^ go (0, t)) fields) ^ "}"
              val fdStr =
                case fds of
                  NONE => ""
                | SOME [] => ""
                | SOME fs =>
                    " fd (" ^ String.concatWith "; "
                      (List.map (fn (l, r) =>
                        String.concatWith ", " l ^ " -> " ^ String.concatWith ", " r) fs) ^ ")"
            in
              paren (prec >= 3, rowStr ^ " relation" ^ fdStr)
            end
        | TArrow (a, b) => paren (prec >= 1, go (1, a) ^ " -> " ^ go (0, b))
    in go (0, t) end

  (* The name a message gives a type constructor that the name it was
     declared under would not tell apart: the elaborator sets it to the path
     from the program's top level (Env.qualifiedName), so that a message says
     `WideString.string` and not `string`. NONE keeps the declared name. *)
  val qualifier : (tycon -> string option) ref = ref (fn _ => NONE)
  val () = CompilerState.cellRoot ("Types.qualifier", qualifier)
  fun tyconName (c : tycon) = case !qualifier c of SOME p => p | NONE => #name c

  fun toStringWith (p : printer) t = toStringNamed (fn c => !qualifier c, p) t

  fun toString t = toStringWith (newPrinter ()) t
end
