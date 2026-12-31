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

  and tvar =
      Unbound of {id : int, level : int, kind : kind, eq : bool}
    | Bound of ty

  and kind =
      KPlain
    | KRigid of string                     (* explicit type variable in scope (Section 4.6): unifies with nothing but variables *)
    | KOverload of string list             (* admissible kinds of overloading types (Overload) *)
    | KFlex of (string * ty) list * flexgroup
        (* known fields of a flexible record, and the variables that stand
           for the same record (a generalised one and its instances): when
           one of them learns its full set of labels, all of them do *)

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

  (* Mid's erased type (docs/ir.md, The erased type; D12 of the
     mid-proposals roadmap): what a value is cast to where its type is not
     known, as an existential's hidden field of rhc's. No datatype and no
     value of its own, so that Lower gives it no representation (RAny); made
     and taken apart only by a cast, and equal to itself alone, never a
     wildcard. No program of SML names it. Stamps 18 and 19 are Mid's arrows
     as type names (Ty.arrowStamp). *)
  val anyTycon = mk ("any", 20, 0, false)

  (* A ticket (docs/ir.md, What fibers share; the concurrent-runtime
     roadmap's D48): the word an atomic cell of type t held when it was
     read, by which atomic_swap knows whether the cell holds it still. No
     datatype and not t, so that Lower gives it no representation (RAny):
     no pass keeps a real's bits or a tuple's fields in its place and makes
     the value again, which would be another word. A program of SML names it
     `t _prim "ticket"`, with --allow-prim, and has one of atomic_ticket
     alone, and its value of ticket_value. Stamps 21 to 28 are Mid's flat
     types (Ty.flatStamp). *)
  val ticketTycon = mk ("ticket", 29, 1, false)

  val builtinTycons =
    [intTycon, wordTycon, realTycon, charTycon, stringTycon, boolTycon, listTycon, refTycon,
     exnTycon, arrayTycon, vectorTycon, int64Tycon, word64Tycon, bytearrayTycon, realarrayTycon,
     intinfTycon, suspTycon, anyTycon, ticketTycon]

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

  (* Generative stamps produced when the Basis Library seals Int64, Word64,
     and IntInf at declaration, tracked alongside the underlying prim stamps. *)
  val sealedInt64 : int option ref = ref NONE
  val () = CompilerState.cellRoot ("Types.sealedInt64", sealedInt64)
  val sealedWord64 : int option ref = ref NONE
  val () = CompilerState.cellRoot ("Types.sealedWord64", sealedWord64)
  val sealedIntInf : int option ref = ref NONE
  val () = CompilerState.cellRoot ("Types.sealedIntInf", sealedIntInf)

  fun sealedName (c : tycon, fcn : tyfcn option) : string =
    case fcn of
      SOME f =>
        let
          val base =
            case f of
              TName bc => SOME (#stamp bc)
            | TAbbrev ([], TCon (bc, [])) => SOME (#stamp bc)
            | _ => NONE
        in
          case base of
            SOME s =>
              if s = #stamp int64Tycon andalso not (isSome (!sealedInt64)) then #name int64Tycon
              else if s = #stamp word64Tycon andalso not (isSome (!sealedWord64)) then #name word64Tycon
              else if s = #stamp intinfTycon andalso not (isSome (!sealedIntInf)) then #name intinfTycon
              else #name c
          | NONE => #name c
        end
    | NONE => #name c

  fun noteSealed (stamp : int, fcn : tyfcn) : unit =
    let
      val base =
        case fcn of
          TName c => SOME (#stamp c)
        | TAbbrev ([], TCon (c, [])) => SOME (#stamp c)
        | _ => NONE
    in
      case base of
        SOME s =>
          if s = #stamp int64Tycon then
            (case !sealedInt64 of NONE => sealedInt64 := SOME stamp | SOME _ => ())
          else if s = #stamp word64Tycon then
            (case !sealedWord64 of NONE => sealedWord64 := SOME stamp | SOME _ => ())
          else if s = #stamp intinfTycon then
            (case !sealedIntInf of NONE => sealedIntInf := SOME stamp | SOME _ => ())
          else ()
      | NONE => ()
    end

  fun isInt64Stamp (s : int) : bool =
    s = #stamp int64Tycon orelse (case !sealedInt64 of SOME s' => s = s' | NONE => false)
  fun isWord64Stamp (s : int) : bool =
    s = #stamp word64Tycon orelse (case !sealedWord64 of SOME s' => s = s' | NONE => false)
  fun isIntInfStamp (s : int) : bool =
    s = #stamp intinfTycon orelse (case !sealedIntInf of SOME s' => s = s' | NONE => false)
  fun defaultInt64Ty () : ty =
    case !sealedInt64 of SOME s => TCon (mk ("Int64.int", s, 0, true), []) | NONE => int64Ty
  fun defaultWord64Ty () : ty =
    case !sealedWord64 of SOME s => TCon (mk ("Word64.word", s, 0, true), []) | NONE => word64Ty

  (* The same name with another equality attribute. *)
  fun withEq (c : tycon, eq) : tycon = mk (#name c, #stamp c, #arity c, eq)

  (* The first type variables are kept for the foralls of the slots of
     structures' records (Translate.polyTy) *)
  val slotTvars = 32
  val tvarCounter = ref slotTvars
  val () = CompilerState.cellRoot ("Types.tvarCounter", tvarCounter)
  val () = Pass.counter tvarCounter
  fun freshTvar (level, kind, eq) =
    let val id = !tvarCounter
    in tvarCounter := id + 1; TVar (ref (Unbound {id = id, level = level, kind = kind, eq = eq})) end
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

  (* --- record labels --- *)
  fun isNumericLabel s =
    String.size s > 0 andalso String.sub (s, 0) <> #"0" andalso CharVector.all Char.isDigit s

  fun labelCompare (a, b) =
    case (isNumericLabel a, isNumericLabel b) of
      (true, true) =>
        if String.size a <> String.size b then Int.compare (String.size a, String.size b)
        else String.compare (a, b)
    | (true, false) => LESS
    | (false, true) => GREATER
    | (false, false) => String.compare (a, b)

  (* a record's fields in the order of its labels (of two of one label the
     later first): as they are where they are in it, as most are *)
  fun sortFields (fields : (string * 'a) list) =
    let
      fun sorted ((l, _) :: (rest as (l', _) :: _)) = labelCompare (l, l') = LESS andalso sorted rest
        | sorted _ = true
    in if sorted fields then fields else ListSort.sort (fn ((a, _), (b, _)) => labelCompare (a, b)) (List.rev fields) end

  (* xs sorted by less, by a merge sort: stable (of two neither of which is
     less than the other, the first stays first, as an insertion after its
     equals keeps it), in n log n steps, each loop a tail call. What sorts a
     datatype's constructors, by name or by tag, so that a datatype of N
     costs N log N and not N^2 (docs/plans/performance/big-adts.md) *)
  fun sortBy (less : 'a * 'a -> bool) (xs : 'a list) : 'a list =
    ListSort.sort (fn (a, b) => if less (a, b) then LESS else if less (b, a) then GREATER else EQUAL) xs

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
    case prune t of
      TVar (ref (Unbound {kind = KFlex (fields, _), ...})) =>
        List.app (fn (_, a) => noEscape (first, sp, a)) fields
    | TVar _ => ()
    | TCon (c, args) =>
        if #stamp c >= first then Error.error (sp, "local datatype escapes its scope: " ^ #name c)
        else List.app (fn a => noEscape (first, sp, a)) args
    | TRecord fields => List.app (fn (_, a) => noEscape (first, sp, a)) fields
    | TArrow (a, b) => (noEscape (first, sp, a); noEscape (first, sp, b))

  (* Fully dereference (for the backend). *)
  fun resolve t =
    case prune t of
      TVar r => TVar r
    | TCon (c, args) => TCon (c, List.map resolve args)
    | TRecord fs => TRecord (List.map (fn (l, t) => (l, resolve t)) fs)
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
    (case prune t of
       t' as TVar _ => t'
     | t' as TCon (c, args) =>
         let
           val n = !changes
           val args' = realizeList (phi, args)
         in
           case IntMap.find (phi, #stamp c) of
             SOME f => (changed (); applyFcn (f, args'))
           | NONE => if !changes = n then t' else TCon (c, args')
         end
     | t' as TRecord fields =>
         let
           val n = !changes
           val fields' = realizeFields (phi, fields)
         in if !changes = n then t' else TRecord fields' end
     | t' as TArrow (a, b) =>
         let
           val n = !changes
           val a' = realize (phi, a)
           val b' = realize (phi, b)
         in if !changes = n then t' else TArrow (a', b') end)

  and realizeList (phi : realisation, l : ty list) : ty list =
    case l of
      [] => l
    | a :: rest =>
        let
          val n = !changes
          val a' = realize (phi, a)
          val rest' = realizeList (phi, rest)
        in if !changes = n then l else a' :: rest' end

  and realizeFields (phi : realisation, l : (string * ty) list) : (string * ty) list =
    case l of
      [] => l
    | (lab, a) :: rest =>
        let
          val n = !changes
          val a' = realize (phi, a)
          val rest' = realizeFields (phi, rest)
        in if !changes = n then l else (lab, a') :: rest' end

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
             | Bound _ => "?")
        | TCon (c, []) => tcName c
        | TCon (c, [a]) => go (3, a) ^ " " ^ tcName c
        | TCon (c, args) => "(" ^ String.concatWith ", " (List.map (fn a => go (0, a)) args) ^ ") " ^ tcName c
        | TRecord [] => "unit"
        | TRecord fields =>
            if isTuple fields then
              paren (prec >= 2, String.concatWith " * " (List.map (fn (_, t) => go (2, t)) fields))
            else "{" ^ String.concatWith ", " (List.map (fn (l, t) => l ^ " : " ^ go (0, t)) fields) ^ "}"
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
  (* a type name alone, as a type printed shows it *)
  fun tyconNameWith ({tycons, ...} : printer) (c : tycon) =
    case !qualifier c of SOME n => n | NONE => distinctName (tycons, #name c, #stamp c)

  fun toString t = toStringWith (newPrinter ()) t
end
