(* Implements: SCM_EXPAND *)
structure ScmExpand :> SCM_EXPAND =
struct
  structure S = ScmSource
  structure D = ScmDialect
  structure Da = ScmDatum
  structure Sc = ScmScopes
  structure Stx = ScmSyntaxObj
  structure C = ScmCore
  structure L = ScmLetrec
  structure CL = ScmCoreLint
  structure I = ScmInterp

  exception ExpandError of S.span * string

  fun formatError (sp : S.span, msg : string) : string =
    S.formatSpan sp ^ ": syntax error: " ^ msg

  fun fail (sp : S.span, msg : string) : 'a =
    raise ExpandError (sp, msg)

  val hasLibraryHook : (string list -> bool) ref = ref (fn _ => false)

  fun setHasLibraryHook (f : string list -> bool) : unit =
    hasLibraryHook := f

  (* ---- Export metadata ---- *)

  datatype exported_target =
      ExpGlobal of C.lib_ref * int * string
    | ExpPrim of string * C.prim_arity
    | ExpCore of string
    | ExpMacro of {
        id : int,
        isVarTrans : bool,
        transformer : C.program,
        scopesUsed : Sc.t list
      }

  type exported_binding = {
    name : string,
    phase : int,
    scopes : Sc.t,
    target : exported_target
  }

  (* ---- Internal opaque values in expand-time ScmInterp ---- *)

  exception EStx of Stx.stx
  exception EVarTrans of I.value

  (* ---- Binding table and expander state ---- *)

  datatype binding_kind =
      BindLex of int * string
    | BindGlobal of C.lib_ref * int * string
    | BindPrim of string * C.prim_arity
    | BindCore of string
    | BindPatVar of {stamp : int, depth : int, name : string}
    | BindMacro of int

  type binding = {
    id : int,
    kind : binding_kind,
    imported : bool
  }

  type table = (Sc.t * binding) list IntMap.map StringMap.map

  datatype macro_entry = MacroEntry of {
    id : int,
    isVarTrans : bool,
    proc : I.value,
    program : C.program,
    scopesUsed : Sc.t list
  }

  type def_ctx = {
    insideScope : Sc.scope,
    useSiteScopes : Sc.scope list ref
  }

  type expand_ctx = {
    cfg : D.config,
    scopeGen : Sc.gen,
    stampGen : int ref,
    lamIdGen : int ref,
    bindIdGen : int ref,
    macros : macro_entry DynArray.t,
    vm : I.vm,
    callStack : int list ref,
    callIdGen : int ref,
    activeEnvRef : (table * int) option ref,
    strict : bool
  }

  type env = {
    ctx : expand_ctx,
    table : table,
    maxImpScope : Sc.scope
  }

  type expand_result = {
    program : C.program,
    exports : exported_binding list,
    env : env,
    maxStamp : int,
    maxLamId : int
  }

  val expandLib : C.lib_ref = {libPath = ["$expand"], name = "rt"}

  fun toCoreSpan (sp : S.span) : C.span =
    let val p = #start sp in
      {file = #file p, line = #line p, col = #col p}
    end

  fun fromCoreSpan (sp : C.span) : S.span =
    if #file sp = "" andalso #line sp = 0 andalso #col sp = 0 then S.noSpan
    else
      let val p = S.makePos {file = #file sp, line = #line sp, col = #col sp, offset = 0} in
        S.makeSpan (p, p)
      end

  fun freshStamp (ctx : expand_ctx) : int =
    let val s = !(#stampGen ctx) in
      #stampGen ctx := s + 1;
      s
    end

  fun freshLamId (ctx : expand_ctx) : int =
    let val i = !(#lamIdGen ctx) in
      #lamIdGen ctx := i + 1;
      i
    end

  fun freshBindId (ctx : expand_ctx) : int =
    let val i = !(#bindIdGen ctx) in
      #bindIdGen ctx := i + 1;
      i
    end

  fun freshScope (ctx : expand_ctx) : Sc.scope =
    Sc.fresh (#scopeGen ctx)

  (* ---- Datum <-> ScmCore.const_datum & ScmInterp.value ---- *)

  fun realLitToCore (Da.LitExact (Da.ExInt z)) = C.CInt z
    | realLitToCore (Da.LitExact (Da.ExRat (p, q))) = C.CRat (p, q)
    | realLitToCore (Da.LitInexact r) = C.CFlo r

  fun numToCore (Da.LitReal rl) = realLitToCore rl
    | numToCore (Da.LitComp (re, im)) = C.CComp (realLitToCore re, realLitToCore im)

  fun hasDatumLabels (d : Da.datum) : bool =
    case d of
      Da.DLabelDef _ => true
    | Da.DLabelRef _ => true
    | Da.DPair (a, b) => hasDatumLabels a orelse hasDatumLabels b
    | Da.DVec v =>
        let
          val n = Vector.length v
          fun loop i = i < n andalso (hasDatumLabels (Vector.sub (v, i)) orelse loop (i + 1))
        in
          loop 0
        end
    | _ => false

  fun datumToConst (sp : S.span, d : Da.datum) : C.const_datum =
    let
      fun simple x =
        case x of
          Da.DNull => C.CNull
        | Da.DBool b => C.CBool b
        | Da.DChar c => C.CChar c
        | Da.DStr s => C.CStr s
        | Da.DSym s => C.CSym s
        | Da.DNum n => numToCore n
        | Da.DBytevec bv => C.CBytes bv
        | Da.DPair (a, b) => C.CPair (simple a, simple b)
        | Da.DVec v => C.CVec (Vector.map simple v)
        | Da.DLabelDef _ => fail (sp, "internal error: unexpected label in simple datum")
        | Da.DLabelRef _ => fail (sp, "internal error: unexpected label ref in simple datum")
    in
      if not (hasDatumLabels d) then simple d
      else
        let
          val nodes : C.graph_node DynArray.t = DynArray.new (16, C.GAtom C.CNull)
          val labelMap : int IntMap.map ref = ref IntMap.empty

          fun allocNode (gn : C.graph_node) : int =
            let val idx = DynArray.length nodes in
              DynArray.push (nodes, gn);
              idx
            end

          fun build (x : Da.datum) : int =
            case x of
              Da.DLabelDef (id, body) =>
                let
                  val idx = allocNode (C.GAtom C.CNull)
                  val () = labelMap := IntMap.insert (!labelMap, id, idx)
                  val bodyIdx = build body
                  val bodyNode = DynArray.sub (nodes, bodyIdx)
                  val () = DynArray.update (nodes, idx, bodyNode)
                in
                  case body of
                    Da.DPair _ => idx
                  | Da.DVec _ => idx
                  | _ => idx
                end
            | Da.DLabelRef id =>
                (case IntMap.find (!labelMap, id) of
                   SOME idx => idx
                 | NONE => fail (sp, "undefined datum label #" ^ Int.toString id ^ "#"))
            | Da.DPair (a, b) =>
                let
                  val idx = allocNode (C.GAtom C.CNull)
                  val ia = build a
                  val ib = build b
                in
                  DynArray.update (nodes, idx, C.GPair (ia, ib));
                  idx
                end
            | Da.DVec v =>
                let
                  val idx = allocNode (C.GAtom C.CNull)
                  val iv = Vector.map build v
                in
                  DynArray.update (nodes, idx, C.GVec iv);
                  idx
                end
            | _ => allocNode (C.GAtom (simple x))

          val rootIdx = build d
          val nodeVec = Vector.tabulate (DynArray.length nodes, fn i => DynArray.sub (nodes, i))
        in
          C.CGraph {root = rootIdx, nodes = nodeVec}
        end
    end

  fun datumToInterpVal (sp : S.span, d : Da.datum) : I.value =
    I.constToValue (datumToConst (sp, d))

  fun realValToLit (I.RInt z) = Da.LitExact (Da.ExInt z)
    | realValToLit (I.RRat q) =
        if Rational.isInt q then Da.LitExact (Da.ExInt (Rational.num q))
        else Da.LitExact (Da.ExRat (Rational.num q, Rational.den q))
    | realValToLit (I.RFlo f) = Da.LitInexact f

  fun interpValToDatum (sp : S.span, v0 : I.value) : Da.datum =
    let
      datatype node_key =
          PairKey of I.value ref
        | VecKey of I.value array

      val seen : (node_key * int) list ref = ref []
      val counts : int IntMap.map ref = ref IntMap.empty
      val nextId = ref 0

      fun findKey (k : node_key) : int option =
        let
          fun loop [] = NONE
            | loop ((PairKey r1, id) :: rest) =
                (case k of PairKey r2 => if r1 = r2 then SOME id else loop rest | _ => loop rest)
            | loop ((VecKey a1, id) :: rest) =
                (case k of VecKey a2 => if a1 = a2 then SOME id else loop rest | _ => loop rest)
        in
          loop (!seen)
        end

      fun scan (v : I.value) : unit =
        case v of
          I.VPair (ca, cd, _) =>
            let val k = PairKey ca in
              case findKey k of
                SOME id =>
                  let val c = Option.getOpt (IntMap.find (!counts, id), 1) in
                    counts := IntMap.insert (!counts, id, c + 1)
                  end
              | NONE =>
                  let val id = !nextId in
                    nextId := id + 1;
                    seen := (k, id) :: !seen;
                    counts := IntMap.insert (!counts, id, 1);
                    scan (!ca);
                    scan (!cd)
                  end
            end
        | I.VVec (arr, _) =>
            let val k = VecKey arr in
              case findKey k of
                SOME id =>
                  let val c = Option.getOpt (IntMap.find (!counts, id), 1) in
                    counts := IntMap.insert (!counts, id, c + 1)
                  end
              | NONE =>
                  let val id = !nextId in
                    nextId := id + 1;
                    seen := (k, id) :: !seen;
                    counts := IntMap.insert (!counts, id, 1);
                    Array.app scan arr
                  end
            end
        | _ => ()

      val () = scan v0
      val emitted : IntSet.set ref = ref IntSet.empty

      fun emit (v : I.value) : Da.datum =
        case v of
          I.VNull => Da.DNull
        | I.VBool b => Da.DBool b
        | I.VChar c => Da.DChar c
        | I.VSym s => Da.DSym s
        | I.VStr (arr, _) => Da.DStr (Utf8.implode (Array.foldr op:: [] arr))
        | I.VInt z => Da.DNum (Da.LitReal (Da.LitExact (Da.ExInt z)))
        | I.VRat q =>
            if Rational.isInt q then Da.DNum (Da.LitReal (Da.LitExact (Da.ExInt (Rational.num q))))
            else Da.DNum (Da.LitReal (Da.LitExact (Da.ExRat (Rational.num q, Rational.den q))))
        | I.VFlo r => Da.DNum (Da.LitReal (Da.LitInexact r))
        | I.VComp (re, im) => Da.DNum (Da.LitComp (realValToLit re, realValToLit im))
        | I.VBytes (arr, _) =>
            Da.DBytevec (Word8Vector.tabulate (Word8Array.length arr, fn i => Word8Array.sub (arr, i)))
        | I.VOpaque (EStx s) => Stx.syntaxToDatum s
        | I.VPair (ca, cd, _) =>
            let
              val id = Option.valOf (findKey (PairKey ca))
              val cnt = Option.getOpt (IntMap.find (!counts, id), 1)
            in
              if cnt > 1 then
                if IntSet.member (!emitted, id) then Da.DLabelRef id
                else (
                  emitted := IntSet.add (!emitted, id);
                  Da.DLabelDef (id, Da.DPair (emit (!ca), emit (!cd)))
                )
              else
                Da.DPair (emit (!ca), emit (!cd))
            end
        | I.VVec (arr, _) =>
            let
              val id = Option.valOf (findKey (VecKey arr))
              val cnt = Option.getOpt (IntMap.find (!counts, id), 1)
            in
              if cnt > 1 then
                if IntSet.member (!emitted, id) then Da.DLabelRef id
                else (
                  emitted := IntSet.add (!emitted, id);
                  Da.DVec (Vector.tabulate (Array.length arr, fn i => emit (Array.sub (arr, i))))
                )
              else
                Da.DVec (Vector.tabulate (Array.length arr, fn i => emit (Array.sub (arr, i))))
            end
        | _ => fail (sp, "non-datum value in syntax object conversion: " ^ I.valueToString v)
    in
      emit v0
    end

  fun interpValToStxWith (sp : S.span, tmpl : Stx.stx, v0 : I.value) : Stx.stx =
    case v0 of
      I.VOpaque (EStx s) => s
    | _ => Stx.datumToSyntaxWithSpan (tmpl, interpValToDatum (sp, v0), Stx.syntaxSourceSpan tmpl)

  (* ---- Phase-indexed binding table operations ---- *)

  fun tableInsert (tbl : table, sym : string, phase : int, scs : Sc.t, b : binding) : table =
    let
      val phMap = Option.getOpt (StringMap.find (tbl, sym), IntMap.empty)
      val entries = Option.getOpt (IntMap.find (phMap, phase), [])
      fun replace [] = [(scs, b)]
        | replace ((s0, b0) :: rest) =
            if Sc.equal (s0, scs) then (scs, b) :: rest
            else (s0, b0) :: replace rest
      val phMap' = IntMap.insert (phMap, phase, replace entries)
    in
      StringMap.insert (tbl, sym, phMap')
    end

  fun selectMaximal (sp : S.span, sym : string, matches : (Sc.t * binding) list) : binding option =
    case matches of
      [] => NONE
    | [(_, b)] => SOME b
    | _ =>
        let
          val maxPair =
            List.foldl (fn (cand as (cs, _), best as (bs, _)) =>
              if Sc.size cs > Sc.size bs then cand else best)
              (hd matches) (tl matches)
          val (maxScs, maxBind) = maxPair
          val unambiguous =
            List.all (fn (cs, _) => Sc.isSubset (cs, maxScs)) matches
        in
          if unambiguous then SOME maxBind
          else fail (sp, "ambiguous binding for identifier: " ^ sym)
        end

  fun resolveInTable (tbl : table, phasing : D.phasing, sym : string, scs : Sc.t, phase : int, sp : S.span) : binding option =
    let
      fun findAt (ph : int, importedOnly : bool) : binding option =
        case StringMap.find (tbl, sym) of
          NONE => NONE
        | SOME phMap =>
            case IntMap.find (phMap, ph) of
              NONE => NONE
            | SOME entries =>
                let
                  val matches =
                    List.filter (fn (bScs, b) =>
                      (not importedOnly orelse #imported b) andalso Sc.isSubset (bScs, scs))
                      entries
                in
                  selectMaximal (sp, sym, matches)
                end
    in
      case findAt (phase, false) of
        SOME b => SOME b
      | NONE =>
          if phasing = D.Implicit andalso phase <> 0 then
            findAt (0, true)
          else NONE
    end

  fun findOtherPhaseHint (tbl : table, sym : string, scs : Sc.t, curPhase : int) : int option =
    case StringMap.find (tbl, sym) of
      NONE => NONE
    | SOME phMap =>
        let
          val phases = IntMap.listItemsi phMap
          fun check [] = NONE
            | check ((ph, entries) :: rest) =
                if ph <> curPhase andalso
                   List.exists (fn (bScs, _) => Sc.isSubset (bScs, scs)) entries
                then SOME ph
                else check rest
        in
          check phases
        end

  fun resolveIdent (tbl : table, phasing : D.phasing, phase : int, id : Stx.stx) : binding option =
    case (Stx.identName id, Stx.identScopes id) of
      (SOME sym, SOME scs) =>
        resolveInTable (tbl, phasing, sym, scs, phase, Stx.syntaxSourceSpan id)
    | _ => NONE

  fun freeIdentifierEqRaw (tbl : table, phasing : D.phasing, phase : int, a : Stx.stx, b : Stx.stx) : bool =
    Stx.freeIdentifierEq
      (fn s => Option.map #id (resolveIdent (tbl, phasing, phase, s)))
      (a, b)

  fun freeIdentifierEq (e : env, phase : int, a : Stx.stx, b : Stx.stx) : bool =
    freeIdentifierEqRaw (#table e, #phasing (#cfg (#ctx e)), phase, a, b)

  (* ---- Expand-time primitives and ScmInterp VM ---- *)

  val expandPrimitivesList : (string * int) list = [
    ("identifier?", 1),
    ("bound-identifier=?", 2),
    ("free-identifier=?", 3),
    ("syntax->datum", 4),
    ("datum->syntax", 5),
    ("generate-temporaries", 6),
    ("syntax-violation", 7),
    ("make-variable-transformer", 8),
    ("$stx-mk-id", 9),
    ("$stx-mk-atom", 10),
    ("$stx-mk-pair", 11),
    ("$stx-mk-vec", 12),
    ("$stx-pair?", 13),
    ("$stx-car", 14),
    ("$stx-cdr", 15),
    ("$stx-null?", 16),
    ("$stx-vec->list", 17),
    ("$stx-list->vec", 18),
    ("$stx-atom=?", 19),
    ("$stx-free-id=?", 20),
    ("$stx-split-ellipsis", 21),
    ("$stx-append", 22),
    ("$stx-splice-append", 23),
    ("$stx-ensure", 24),
    ("$stx-transpose", 25),
    ("assertion-violation", 26),
    ("syntax-error", 27),
    ("list->vector", 28),
    ("vector->list", 29),
    ("caar", 30), ("cadr", 31), ("cdar", 32), ("cddr", 33),
    ("caaar", 34), ("caadr", 35), ("cadar", 36), ("caddr", 37),
    ("cdaar", 38), ("cdadr", 39), ("cddar", 40), ("cdddr", 41),
    ("caaaar", 42), ("caaadr", 43), ("caadar", 44), ("caaddr", 45),
    ("cadaar", 46), ("cadadr", 47), ("caddar", 48), ("cadddr", 49),
    ("cdaaar", 50), ("cdaadr", 51), ("cdadar", 52), ("cdaddr", 53),
    ("cddaar", 54), ("cddadr", 55), ("cdddar", 56), ("cddddr", 57),
    ("values", 58),
    ("call-with-values", 59),
    ("map", 60),
    ("for-each", 61),
    ("memq", 62), ("memv", 63), ("member", 64),
    ("assq", 65), ("assv", 66), ("assoc", 67),
    ("filter", 68), ("find", 69), ("for-all", 70), ("exists", 71),
    ("fold-left", 72), ("fold-right", 73),
    ("$stx-fail", 74)
  ]

  val baseCoreRuntimePrims : (string * C.prim_arity) list = [
    ("null?", C.PrimExact 1),
    ("pair?", C.PrimExact 1),
    ("boolean?", C.PrimExact 1),
    ("char?", C.PrimExact 1),
    ("symbol?", C.PrimExact 1),
    ("string?", C.PrimExact 1),
    ("vector?", C.PrimExact 1),
    ("procedure?", C.PrimExact 1),
    ("number?", C.PrimExact 1),
    ("complex?", C.PrimExact 1),
    ("real?", C.PrimExact 1),
    ("rational?", C.PrimExact 1),
    ("integer?", C.PrimExact 1),
    ("exact?", C.PrimExact 1),
    ("inexact?", C.PrimExact 1),
    ("eof-object?", C.PrimExact 1),
    ("eq?", C.PrimExact 2),
    ("eqv?", C.PrimExact 2),
    ("equal?", C.PrimExact 2),
    ("not", C.PrimExact 1),
    ("cons", C.PrimExact 2),
    ("car", C.PrimExact 1),
    ("cdr", C.PrimExact 1),
    ("set-car!", C.PrimExact 2),
    ("set-cdr!", C.PrimExact 2),
    ("list", C.PrimAtLeast 0),
    ("length", C.PrimExact 1),
    ("append", C.PrimAtLeast 0),
    ("reverse", C.PrimExact 1),
    ("list?", C.PrimExact 1),
    ("+", C.PrimAtLeast 0),
    ("-", C.PrimAtLeast 1),
    ("*", C.PrimAtLeast 0),
    ("/", C.PrimAtLeast 1),
    ("=", C.PrimAtLeast 2),
    ("<", C.PrimAtLeast 2),
    (">", C.PrimAtLeast 2),
    ("<=", C.PrimAtLeast 2),
    (">=", C.PrimAtLeast 2),
    ("quotient", C.PrimExact 2),
    ("remainder", C.PrimExact 2),
    ("modulo", C.PrimExact 2),
    ("abs", C.PrimExact 1),
    ("zero?", C.PrimExact 1),
    ("positive?", C.PrimExact 1),
    ("negative?", C.PrimExact 1),
    ("even?", C.PrimExact 1),
    ("odd?", C.PrimExact 1),
    ("min", C.PrimAtLeast 1),
    ("max", C.PrimAtLeast 1),
    ("gcd", C.PrimAtLeast 0),
    ("lcm", C.PrimAtLeast 0),
    ("exact->inexact", C.PrimExact 1),
    ("inexact->exact", C.PrimExact 1),
    ("numerator", C.PrimExact 1),
    ("denominator", C.PrimExact 1),
    ("real-part", C.PrimExact 1),
    ("imag-part", C.PrimExact 1),
    ("make-rectangular", C.PrimExact 2),
    ("make-polar", C.PrimExact 2),
    ("magnitude", C.PrimExact 1),
    ("angle", C.PrimExact 1),
    ("number->string", C.PrimRange (1, 2)),
    ("string->number", C.PrimRange (1, 2)),
    ("char->integer", C.PrimExact 1),
    ("integer->char", C.PrimExact 1),
    ("char=?", C.PrimAtLeast 2),
    ("char<?", C.PrimAtLeast 2),
    ("char>?", C.PrimAtLeast 2),
    ("char<=?", C.PrimAtLeast 2),
    ("char>=?", C.PrimAtLeast 2),
    ("make-string", C.PrimRange (1, 2)),
    ("string-length", C.PrimExact 1),
    ("string-ref", C.PrimExact 2),
    ("string-set!", C.PrimExact 3),
    ("string=?", C.PrimAtLeast 2),
    ("string-append", C.PrimAtLeast 0),
    ("substring", C.PrimExact 3),
    ("symbol->string", C.PrimExact 1),
    ("string->symbol", C.PrimExact 1),
    ("make-vector", C.PrimRange (1, 2)),
    ("vector", C.PrimAtLeast 0),
    ("vector-length", C.PrimExact 1),
    ("vector-ref", C.PrimExact 2),
    ("vector-set!", C.PrimExact 3),
    ("input-port?", C.PrimExact 1),
    ("output-port?", C.PrimExact 1),
    ("current-input-port", C.PrimExact 0),
    ("current-output-port", C.PrimExact 0),
    ("open-input-file", C.PrimExact 1),
    ("open-output-file", C.PrimExact 1),
    ("close-input-port", C.PrimExact 1),
    ("close-output-port", C.PrimExact 1),
    ("read", C.PrimRange (0, 1)),
    ("apply", C.PrimAtLeast 2),
    ("error", C.PrimAtLeast 1)
  ]

  val r4rsExtraRuntimePrims : (string * C.prim_arity) list = [
    ("char-ready?", C.PrimRange (0, 1)),
    ("%set-current-input-port!", C.PrimExact 1),
    ("%set-current-output-port!", C.PrimExact 1),
    ("%transcript-on", C.PrimExact 1),
    ("%transcript-off", C.PrimExact 0)
  ]

  val modernRuntimePrims : (string * C.prim_arity) list = [
    ("bytevector?", C.PrimExact 1),
    ("make-bytevector", C.PrimRange (1, 2)),
    ("bytevector-length", C.PrimExact 1),
    ("bytevector-u8-ref", C.PrimExact 2),
    ("bytevector-u8-set!", C.PrimExact 3),
    ("fixnum?", C.PrimExact 1),
    ("void", C.PrimExact 0),
    ("void?", C.PrimExact 1),
    ("boolean=?", C.PrimAtLeast 2),
    ("symbol=?", C.PrimAtLeast 2),
    ("exact", C.PrimExact 1),
    ("inexact", C.PrimExact 1),
    ("current-jiffy", C.PrimExact 0),
    ("current-second", C.PrimExact 0),
    ("jiffies-per-second", C.PrimExact 0),
    ("command-line", C.PrimExact 0),
    ("file-exists?", C.PrimExact 1),
    ("delete-file", C.PrimExact 1),
    ("open-binary-input-file", C.PrimExact 1),
    ("open-binary-output-file", C.PrimExact 1),
    ("exit", C.PrimRange (0, 1)),
    ("emergency-exit", C.PrimRange (0, 1)),
    ("get-environment-variable", C.PrimExact 1),
    ("get-environment-variables", C.PrimExact 0),
    ("port?", C.PrimExact 1),
    ("textual-port?", C.PrimExact 1),
    ("binary-port?", C.PrimExact 1),
    ("input-port-open?", C.PrimExact 1),
    ("output-port-open?", C.PrimExact 1),
    ("current-error-port", C.PrimExact 0),
    ("close-port", C.PrimExact 1),
    ("read-char", C.PrimRange (0, 1)),
    ("peek-char", C.PrimRange (0, 1)),
    ("write-char", C.PrimRange (1, 2)),
    ("newline", C.PrimRange (0, 1)),
    ("flush-output-port", C.PrimRange (0, 1)),
    ("display", C.PrimRange (1, 2)),
    ("write", C.PrimRange (1, 2)),
    ("read-u8", C.PrimRange (0, 1)),
    ("peek-u8", C.PrimRange (0, 1)),
    ("u8-ready?", C.PrimRange (0, 1)),
    ("write-u8", C.PrimRange (1, 2))
  ]

  val coreRuntimePrims : (string * C.prim_arity) list =
    baseCoreRuntimePrims @ r4rsExtraRuntimePrims @ modernRuntimePrims

  fun runtimePrimsForStd (std : D.std) : (string * C.prim_arity) list =
    case std of
      D.Ieee1178 => baseCoreRuntimePrims
    | D.R4rs => baseCoreRuntimePrims @ r4rsExtraRuntimePrims
    | D.R5rs => baseCoreRuntimePrims @ r4rsExtraRuntimePrims
    | D.R7rsSmall => coreRuntimePrims
    | D.R6rs => coreRuntimePrims

  val corePrimSlotMap : int StringMap.map =
    #1 (List.foldl (fn ((nm, _), (m, i)) => (StringMap.insert (m, nm, i), i + 1))
                   (StringMap.empty, 100) coreRuntimePrims)

  val expandPrimSlotMap : int StringMap.map =
    List.foldl (fn ((nm, slot), m) => StringMap.insert (m, nm, slot))
               StringMap.empty expandPrimitivesList

  fun lookupExpandGlobalSlot (nm : string) : int option =
    case StringMap.find (expandPrimSlotMap, nm) of
      SOME s => SOME s
    | NONE => StringMap.find (corePrimSlotMap, nm)

  fun expandSlotRef (nm : string) : C.core_exp =
    case lookupExpandGlobalSlot nm of
      SOME s => C.Global (expandLib, s)
    | NONE => C.Lit C.CVoid

  fun valToStr (I.VStr (arr, _)) : string =
        Utf8.implode (Array.foldr op:: [] arr)
    | valToStr v = I.valueToString v

  fun strToVal (s : string) : I.value =
    I.VStr (Array.fromList (Utf8.explode s), false)

  fun listValToSml (v : I.value) : I.value list option =
    let
      fun loop (I.VNull, acc) = SOME (List.rev acc)
        | loop (I.VPair (ca, cd, _), acc) = loop (!cd, !ca :: acc)
        | loop _ = NONE
    in
      loop (v, [])
    end

  fun smlToListVal (xs : I.value list) : I.value =
    List.foldr (fn (x, acc) => I.VPair (ref x, ref acc, true)) I.VNull xs

  fun buildExpandExtraPrims (
        cfg : D.config,
        scopeGen : Sc.gen,
        activeEnvRef : (table * int) option ref
      ) : (string * (I.value list -> I.prim_result)) list =
    let
      fun ok v = I.PrimVal v
      fun err msg = I.PrimRaise (strToVal msg)

      fun cxr (ops : bool list) (v : I.value) : I.prim_result =
        let
          fun step ([], x) = ok x
            | step (isCar :: rest, I.VPair (ca, cd, _)) =
                step (rest, if isCar then !ca else !cd)
            | step _ = err "expected pair in cxr"
        in
          step (List.rev ops, v)
        end

      fun eqTest (kind : int, a : I.value, b : I.value) : bool =
        case kind of
          0 => (case (a, b) of
                  (I.VSym x, I.VSym y) => x = y
                | (I.VInt x, I.VInt y) => x = y
                | (I.VBool x, I.VBool y) => x = y
                | (I.VChar x, I.VChar y) => x = y
                | (I.VNull, I.VNull) => true
                | (I.VPair (r1, _, _), I.VPair (r2, _, _)) => r1 = r2
                | (I.VVec (a1, _), I.VVec (a2, _)) => a1 = a2
                | _ => false)
        | 1 => I.valueEq (a, b) (* eqv approximation on atoms *)
        | _ => I.valueEq (a, b)

      fun memHelper (kind : int, k : I.value, lst : I.value) : I.prim_result =
        let
          fun loop (I.VNull) = ok (I.VBool false)
            | loop (cur as I.VPair (ca, cd, _)) =
                if eqTest (kind, k, !ca) then ok cur else loop (!cd)
            | loop _ = err "expected proper list"
        in
          loop lst
        end

      fun assocHelper (kind : int, k : I.value, lst : I.value) : I.prim_result =
        let
          fun loop (I.VNull) = ok (I.VBool false)
            | loop (I.VPair (ca, cd, _)) =
                (case !ca of
                   p as I.VPair (ka, _, _) =>
                     if eqTest (kind, k, !ka) then ok p else loop (!cd)
                 | _ => err "expected alist pair")
            | loop _ = err "expected proper list"
        in
          loop lst
        end

      fun parseScopesVal (I.VNull) : Sc.t = Sc.empty
        | parseScopesVal v =
            case listValToSml v of
              SOME xs =>
                Sc.fromList (List.mapPartial (fn I.VInt z => SOME (IntInf.toInt z) | _ => NONE) xs)
            | NONE => Sc.empty

      fun parseSpanVal (I.VStr (fArr, _), I.VInt l, I.VInt c) : S.span =
            let
              val file = Utf8.implode (Array.foldr op:: [] fArr)
              val line = IntInf.toInt l
              val col = IntInf.toInt c
            in
              if file = "" andalso line = 0 andalso col = 0 then S.noSpan
              else
                let val p = S.makePos {file = file, line = line, col = col, offset = 0} in
                  S.makeSpan (p, p)
                end
            end
        | parseSpanVal _ = S.noSpan
    in
      [
        ("identifier?", fn [I.VOpaque (EStx s)] => ok (I.VBool (Stx.isIdentifier s))
                         | [_] => ok (I.VBool false)
                         | _ => err "identifier?: expected 1 argument"),
        ("bound-identifier=?",
         fn [I.VOpaque (EStx a), I.VOpaque (EStx b)] =>
              if Stx.isIdentifier a andalso Stx.isIdentifier b then
                ok (I.VBool (Stx.boundIdentifierEq (a, b)))
              else err "bound-identifier=?: expected two identifiers"
          | _ => err "bound-identifier=?: expected two identifiers"),
        ("free-identifier=?",
         fn [I.VOpaque (EStx a), I.VOpaque (EStx b)] =>
              if Stx.isIdentifier a andalso Stx.isIdentifier b then
                let
                  val res =
                    case !activeEnvRef of
                      SOME (tbl, ph) =>
                        freeIdentifierEqRaw (tbl, #phasing cfg, ph, a, b)
                    | NONE => Stx.identName a = Stx.identName b
                in
                  ok (I.VBool res)
                end
              else err "free-identifier=?: expected two identifiers"
          | _ => err "free-identifier=?: expected two identifiers"),
        ("syntax->datum",
         fn [I.VOpaque (EStx s)] =>
              ok (datumToInterpVal (Stx.syntaxSourceSpan s, Stx.syntaxToDatum s))
          | _ => err "syntax->datum: expected syntax object"),
        ("datum->syntax",
         fn [I.VOpaque (EStx tmpl), d] =>
              if not (Stx.isIdentifier tmpl) then
                err "datum->syntax: expected identifier as first argument"
              else
                ok (I.VOpaque (EStx (interpValToStxWith (Stx.syntaxSourceSpan tmpl, tmpl, d))))
          | _ => err "datum->syntax: expected identifier and datum"),
        ("generate-temporaries",
         fn [arg] =>
              let
                val count =
                  case arg of
                    I.VOpaque (EStx s) =>
                      (case Stx.syntaxList s of
                         SOME xs => SOME (List.length xs)
                       | NONE => NONE)
                  | _ => Option.map List.length (listValToSml arg)
              in
                case count of
                  NONE => err "generate-temporaries: expected list or syntax list"
                | SOME n =>
                    let
                      fun mk i =
                        let
                          val sc = Sc.fresh scopeGen
                          val nm = "g$" ^ Int.toString sc ^ "_" ^ Int.toString i
                        in
                          I.VOpaque (EStx (Stx.makeIdent (nm, Sc.singleton sc, S.noSpan)))
                        end
                    in
                      ok (smlToListVal (List.tabulate (n, mk)))
                    end
              end
          | _ => err "generate-temporaries: expected 1 argument"),
        ("syntax-violation",
         fn (who :: msg :: rest) =>
              let
                val whoStr =
                  case who of
                    I.VBool false => ""
                  | I.VSym s => s ^ ": "
                  | I.VStr _ => valToStr who ^ ": "
                  | _ => ""
                val msgStr = valToStr msg
                val locPrefix =
                  case rest of
                    I.VOpaque (EStx s) :: _ =>
                      let val sp = Stx.syntaxSourceSpan s in
                        if S.isNoSpan sp then "" else S.formatSpan sp ^ ": "
                      end
                  | _ => ""
              in
                err (locPrefix ^ whoStr ^ msgStr)
              end
          | _ => err "syntax-violation: expected at least 2 arguments"),
        ("syntax-error",
         fn (msg :: _) => err ("syntax-error: " ^ valToStr msg)
          | [] => err "syntax-error"),
        ("assertion-violation",
         fn (who :: msg :: _) => err (valToStr who ^ ": " ^ valToStr msg)
          | _ => err "assertion-violation"),
        ("make-variable-transformer",
         fn [proc as I.VProc _] => ok (I.VOpaque (EVarTrans proc))
          | [proc as I.VCont _] => ok (I.VOpaque (EVarTrans proc))
          | _ => err "make-variable-transformer: expected procedure"),
        ("$stx-mk-id",
         fn [I.VSym nm, scList, f, l, c] =>
              ok (I.VOpaque (EStx (Stx.makeIdent (nm, parseScopesVal scList, parseSpanVal (f, l, c)))))
          | _ => err "$stx-mk-id: bad arguments"),
        ("$stx-mk-atom",
         fn [d, f, l, c] =>
              let
                val sp = parseSpanVal (f, l, c)
                val s = Stx.withSpan (Stx.fromDatum (interpValToDatum (sp, d)), sp)
              in
                ok (I.VOpaque (EStx s))
              end
          | _ => err "$stx-mk-atom: bad arguments"),
        ("$stx-mk-pair",
         fn [I.VOpaque (EStx a), I.VOpaque (EStx d), f, l, c] =>
              ok (I.VOpaque (EStx (Stx.makePair (a, d, parseSpanVal (f, l, c)))))
          | [a, d, f, l, c] =>
              let
                val sp = parseSpanVal (f, l, c)
                val sa = case a of I.VOpaque (EStx s) => s | _ => Stx.fromDatum (interpValToDatum (sp, a))
                val sd = case d of I.VOpaque (EStx s) => s | _ => Stx.fromDatum (interpValToDatum (sp, d))
              in
                ok (I.VOpaque (EStx (Stx.makePair (sa, sd, sp))))
              end
          | _ => err "$stx-mk-pair: bad arguments"),
        ("$stx-mk-vec",
         fn [elems, f, l, c] =>
              let
                val sp = parseSpanVal (f, l, c)
              in
                case listValToSml elems of
                  SOME xs =>
                    let
                      val vec = Vector.fromList (List.map (fn x =>
                        case x of I.VOpaque (EStx s) => s
                                | _ => Stx.fromDatum (interpValToDatum (sp, x))) xs)
                    in
                      ok (I.VOpaque (EStx (Stx.makeVector (vec, sp))))
                    end
                | NONE => err "$stx-mk-vec: expected list"
              end
          | _ => err "$stx-mk-vec: bad arguments"),
        ("$stx-pair?",
         fn [I.VOpaque (EStx s)] => ok (I.VBool (Option.isSome (Stx.syntaxPair s)))
          | [I.VPair _] => ok (I.VBool true)
          | [_] => ok (I.VBool false)
          | _ => err "$stx-pair?: expected 1 arg"),
        ("$stx-car",
         fn [I.VOpaque (EStx s)] =>
              (case Stx.syntaxPair s of
                 SOME (a, _) => ok (I.VOpaque (EStx a))
               | NONE => err "$stx-car: not a syntax pair")
          | [I.VPair (ca, _, _)] => ok (!ca)
          | _ => err "$stx-car: expected syntax pair"),
        ("$stx-cdr",
         fn [I.VOpaque (EStx s)] =>
              (case Stx.syntaxPair s of
                 SOME (_, d) => ok (I.VOpaque (EStx d))
               | NONE => err "$stx-cdr: not a syntax pair")
          | [I.VPair (_, cd, _)] => ok (!cd)
          | _ => err "$stx-cdr: expected syntax pair"),
        ("$stx-null?",
         fn [I.VOpaque (EStx s)] => ok (I.VBool (Stx.isNull s))
          | [I.VNull] => ok (I.VBool true)
          | [_] => ok (I.VBool false)
          | _ => err "$stx-null?: expected 1 arg"),
        ("$stx-vec->list",
         fn [I.VOpaque (EStx s)] =>
              (case Stx.syntaxVector s of
                 SOME v =>
                   ok (smlToListVal (Vector.foldr (fn (e, acc) => I.VOpaque (EStx e) :: acc) [] v))
               | NONE => ok (I.VBool false))
          | [I.VVec (arr, _)] => ok (smlToListVal (Array.foldr op:: [] arr))
          | [_] => ok (I.VBool false)
          | _ => err "$stx-vec->list: expected 1 arg"),
        ("$stx-list->vec",
         fn [lst, f, l, c] =>
              let
                val sp = parseSpanVal (f, l, c)
                fun unwrapList (I.VOpaque (EStx s)) = Stx.syntaxList s
                  | unwrapList v =
                      Option.map (List.map (fn x =>
                        case x of I.VOpaque (EStx s) => s
                                | _ => Stx.fromDatum (interpValToDatum (sp, x)))) (listValToSml v)
              in
                case unwrapList lst of
                  SOME xs => ok (I.VOpaque (EStx (Stx.makeVector (Vector.fromList xs, sp))))
                | NONE => err "$stx-list->vec: expected proper list"
              end
          | _ => err "$stx-list->vec: bad args"),
        ("$stx-atom=?",
         fn [I.VOpaque (EStx s), d] =>
              if Stx.isIdentifier s then ok (I.VBool false)
              else
                let val wanted = interpValToDatum (Stx.syntaxSourceSpan s, d) in
                  ok (I.VBool (Da.equal (Stx.syntaxToDatum s, wanted)))
                end
          | [I.VNull, I.VNull] => ok (I.VBool true)
          | _ => ok (I.VBool false)),
        ("$stx-free-id=?",
         fn [I.VOpaque (EStx input), I.VOpaque (EStx lit)] =>
              if Stx.isIdentifier input andalso Stx.isIdentifier lit then
                let
                  val res =
                    case !activeEnvRef of
                      SOME (tbl, ph) =>
                        freeIdentifierEqRaw (tbl, #phasing cfg, ph, input, lit)
                    | NONE => Stx.identName input = Stx.identName lit
                in
                  ok (I.VBool res)
                end
              else ok (I.VBool false)
          | _ => ok (I.VBool false)),
        ("$stx-split-ellipsis",
         fn [I.VOpaque (EStx s), I.VInt suffixLenZ] =>
              let
                val suffixLen = IntInf.toInt suffixLenZ
                val (elems, tail) = Stx.syntaxImproperList s
                val total = List.length elems
              in
                if total < suffixLen then ok (I.VBool false)
                else
                  let
                    val repLen = total - suffixLen
                    val repElems = List.take (elems, repLen)
                    val sufElems = List.drop (elems, repLen)
                    val sufList = Stx.makeImproperList (sufElems, tail, Stx.syntaxSourceSpan s)
                    val repVal = smlToListVal (List.map (fn e => I.VOpaque (EStx e)) repElems)
                  in
                    ok (I.VPair (ref repVal, ref (I.VOpaque (EStx sufList)), true))
                  end
              end
          | [v as I.VNull, I.VInt suffixLenZ] =>
              if IntInf.toInt suffixLenZ = 0 then ok (I.VPair (ref I.VNull, ref v, true))
              else ok (I.VBool false)
          | [v as I.VPair _, I.VInt suffixLenZ] =>
              let
                val suffixLen = IntInf.toInt suffixLenZ
                fun split (I.VNull, acc) = (List.rev acc, I.VNull)
                  | split (I.VPair (ca, cd, _), acc) = split (!cd, !ca :: acc)
                  | split (I.VOpaque (EStx s), acc) =
                      let val (es, tl) = Stx.syntaxImproperList s in
                        (List.rev acc @ List.map (fn e => I.VOpaque (EStx e)) es, I.VOpaque (EStx tl))
                      end
                  | split (other, acc) = (List.rev acc, other)
                val (elems, tail) = split (v, [])
                val total = List.length elems
              in
                if total < suffixLen then ok (I.VBool false)
                else
                  let
                    val repLen = total - suffixLen
                    val repElems = List.take (elems, repLen)
                    val sufElems = List.drop (elems, repLen)
                    val sufVal = List.foldr (fn (x, acc) => I.VPair (ref x, ref acc, true)) tail sufElems
                    val repVal = smlToListVal repElems
                  in
                    ok (I.VPair (ref repVal, ref sufVal, true))
                  end
              end
          | _ => ok (I.VBool false)),
        ("$stx-append",
         fn [xsVal, tailVal] =>
              let
                val sp = case tailVal of I.VOpaque (EStx s) => Stx.syntaxSourceSpan s | _ => S.noSpan
                val tailStx = case tailVal of I.VOpaque (EStx s) => s | _ => Stx.fromDatum (interpValToDatum (sp, tailVal))
              in
                case listValToSml xsVal of
                  SOME xs =>
                    let
                      val stxXs = List.map (fn x =>
                        case x of I.VOpaque (EStx s) => s | _ => Stx.fromDatum (interpValToDatum (sp, x))) xs
                    in
                      ok (I.VOpaque (EStx (Stx.makeImproperList (stxXs, tailStx, sp))))
                    end
                | NONE => err "$stx-append: expected proper list"
              end
          | _ => err "$stx-append: expected 2 args"),
        ("$stx-splice-append",
         fn [spliceVal, tailVal] =>
              let
                val sp = case tailVal of I.VOpaque (EStx s) => Stx.syntaxSourceSpan s | _ => S.noSpan
                val tailStx = case tailVal of I.VOpaque (EStx s) => s | _ => Stx.fromDatum (interpValToDatum (sp, tailVal))
                val elemsOpt =
                  case spliceVal of
                    I.VOpaque (EStx s) => Stx.syntaxList s
                  | _ =>
                      Option.map (List.map (fn x =>
                        case x of I.VOpaque (EStx s) => s
                                | _ => Stx.fromDatum (interpValToDatum (sp, x)))) (listValToSml spliceVal)
              in
                case elemsOpt of
                  SOME elems => ok (I.VOpaque (EStx (Stx.makeImproperList (elems, tailStx, sp))))
                | NONE => err "unsyntax-splicing: expression did not evaluate to a proper list"
              end
          | _ => err "$stx-splice-append: expected 2 args"),
        ("$stx-ensure",
         fn [v as I.VOpaque (EStx _), _] => ok v
          | [v, I.VOpaque (EStx tmpl)] =>
              let val sp = Stx.syntaxSourceSpan tmpl in
                ok (I.VOpaque (EStx (Stx.withSpan (Stx.fromDatum (interpValToDatum (sp, v)), sp))))
              end
          | [v, _] => ok (I.VOpaque (EStx (Stx.fromDatum (interpValToDatum (S.noSpan, v)))))
          | _ => err "$stx-ensure: expected 2 args"),
        ("$stx-transpose",
         fn [rowsVal, I.VInt nColsZ] =>
              let
                val nCols = IntInf.toInt nColsZ
              in
                case listValToSml rowsVal of
                  NONE => err "$stx-transpose: expected list of rows"
                | SOME [] =>
                    ok (smlToListVal (List.tabulate (nCols, fn _ => I.VNull)))
                | SOME rows =>
                    let
                      val parsed = List.map (fn r => Option.valOf (listValToSml r)) rows
                      fun col i = smlToListVal (List.map (fn r => List.nth (r, i)) parsed)
                    in
                      ok (smlToListVal (List.tabulate (nCols, col)))
                    end
              end
          | _ => err "$stx-transpose: expected 2 args"),
        ("$stx-fail",
         fn [msg, I.VOpaque (EStx s)] =>
              let val sp = Stx.syntaxSourceSpan s in
                err ((if S.isNoSpan sp then "" else S.formatSpan sp ^ ": ") ^ valToStr msg)
              end
          | [msg, v] => err (valToStr msg ^ ": " ^ I.valueToString v)
          | [msg] => err (valToStr msg)
          | _ => err "syntax error"),
        ("list->vector",
         fn [v] =>
              (case listValToSml v of
                 SOME xs => ok (I.VVec (Array.fromList xs, true))
               | NONE => err "list->vector: expected proper list")
          | _ => err "list->vector: expected 1 argument"),
        ("vector->list",
         fn [I.VVec (arr, _)] => ok (smlToListVal (Array.foldr op:: [] arr))
          | _ => err "vector->list: expected vector"),
        ("caar", fn [v] => cxr [true, true] v | _ => err "caar: expected 1 arg"),
        ("cadr", fn [v] => cxr [true, false] v | _ => err "cadr: expected 1 arg"),
        ("cdar", fn [v] => cxr [false, true] v | _ => err "cdar: expected 1 arg"),
        ("cddr", fn [v] => cxr [false, false] v | _ => err "cddr: expected 1 arg"),
        ("caaar", fn [v] => cxr [true, true, true] v | _ => err "caaar: expected 1 arg"),
        ("caadr", fn [v] => cxr [true, true, false] v | _ => err "caadr: expected 1 arg"),
        ("cadar", fn [v] => cxr [true, false, true] v | _ => err "cadar: expected 1 arg"),
        ("caddr", fn [v] => cxr [true, false, false] v | _ => err "caddr: expected 1 arg"),
        ("cdaar", fn [v] => cxr [false, true, true] v | _ => err "cdaar: expected 1 arg"),
        ("cdadr", fn [v] => cxr [false, true, false] v | _ => err "cdadr: expected 1 arg"),
        ("cddar", fn [v] => cxr [false, false, true] v | _ => err "cddar: expected 1 arg"),
        ("cdddr", fn [v] => cxr [false, false, false] v | _ => err "cdddr: expected 1 arg"),
        ("caaaar", fn [v] => cxr [true, true, true, true] v | _ => err "caaaar: expected 1 arg"),
        ("caaadr", fn [v] => cxr [true, true, true, false] v | _ => err "caaadr: expected 1 arg"),
        ("caadar", fn [v] => cxr [true, true, false, true] v | _ => err "caadar: expected 1 arg"),
        ("caaddr", fn [v] => cxr [true, true, false, false] v | _ => err "caaddr: expected 1 arg"),
        ("cadaar", fn [v] => cxr [true, false, true, true] v | _ => err "cadaar: expected 1 arg"),
        ("cadadr", fn [v] => cxr [true, false, true, false] v | _ => err "cadadr: expected 1 arg"),
        ("caddar", fn [v] => cxr [true, false, false, true] v | _ => err "caddar: expected 1 arg"),
        ("cadddr", fn [v] => cxr [true, false, false, false] v | _ => err "cadddr: expected 1 arg"),
        ("cdaaar", fn [v] => cxr [false, true, true, true] v | _ => err "cdaaar: expected 1 arg"),
        ("cdaadr", fn [v] => cxr [false, true, true, false] v | _ => err "cdaadr: expected 1 arg"),
        ("cdadar", fn [v] => cxr [false, true, false, true] v | _ => err "cdadar: expected 1 arg"),
        ("cdaddr", fn [v] => cxr [false, true, false, false] v | _ => err "cdaddr: expected 1 arg"),
        ("cddaar", fn [v] => cxr [false, false, true, true] v | _ => err "cddaar: expected 1 arg"),
        ("cddadr", fn [v] => cxr [false, false, true, false] v | _ => err "cddadr: expected 1 arg"),
        ("cdddar", fn [v] => cxr [false, false, false, true] v | _ => err "cdddar: expected 1 arg"),
        ("cddddr", fn [v] => cxr [false, false, false, false] v | _ => err "cddddr: expected 1 arg"),
        ("memq", fn [k, lst] => memHelper (0, k, lst) | _ => err "memq: expected 2 args"),
        ("memv", fn [k, lst] => memHelper (1, k, lst) | _ => err "memv: expected 2 args"),
        ("member", fn [k, lst] => memHelper (2, k, lst) | _ => err "member: expected 2 args"),
        ("assq", fn [k, lst] => assocHelper (0, k, lst) | _ => err "assq: expected 2 args"),
        ("assv", fn [k, lst] => assocHelper (1, k, lst) | _ => err "assv: expected 2 args"),
        ("assoc", fn [k, lst] => assocHelper (2, k, lst) | _ => err "assoc: expected 2 args")
      ]
    end

  (* Build a `ScmCore` program installing `map`, `for-each`, `filter`, `find`,
     `for-all`, `exists`, `fold-left`, `fold-right`, `values`, `call-with-values`
     into `expandLib` slots so expand-time transformers can invoke them with full
     CPS `call/cc` support. *)
  fun buildExpandHofPrelude () : C.program =
    let
      fun slotOf nm = Option.valOf (lookupExpandGlobalSlot nm)
      val sp = C.noSpan
      fun prim (nm, args) = C.PrimOp (nm, args, sp)
      fun app (f, args) = C.App (f, args, sp)
      fun lam (id, nm, clauses) = C.Lam {id = id, name = SOME nm, clauses = clauses, span = sp}

      (* map1: (lambda (f xs) (letrec* ((go (lambda (l) (if (null? l) '() (cons (f (car l)) (go (cdr l))))))) (go xs))) *)
      val map1Lam =
        lam (1, "map", [
          (C.Fixed 2, [10, 11],
            C.LetrecStar ([(12, lam (2, "map-go", [
              (C.Fixed 1, [13],
                C.If (prim ("null?", [C.Var 13]),
                      C.Lit C.CNull,
                      prim ("cons", [app (C.Var 10, [prim ("car", [C.Var 13])]),
                                     app (C.Var 12, [prim ("cdr", [C.Var 13])])])))
            ]))], app (C.Var 12, [C.Var 11]))),
          (C.AtLeast 2, [14, 15, 16],
            (* multi-list map *)
            C.LetrecStar ([(17, lam (3, "map-n", [
              (C.Fixed 1, [18],
                C.If (prim ("null?", [prim ("car", [C.Var 18])]),
                      C.Lit C.CNull,
                      C.LetrecStar ([
                        (19, lam (4, "cars", [
                          (C.Fixed 1, [20],
                            C.If (prim ("null?", [C.Var 20]), C.Lit C.CNull,
                                  prim ("cons", [prim ("car", [prim ("car", [C.Var 20])]),
                                                 app (C.Var 19, [prim ("cdr", [C.Var 20])])])))])),
                        (21, lam (5, "cdrs", [
                          (C.Fixed 1, [22],
                            C.If (prim ("null?", [C.Var 22]), C.Lit C.CNull,
                                  prim ("cons", [prim ("cdr", [prim ("car", [C.Var 22])]),
                                                 app (C.Var 21, [prim ("cdr", [C.Var 22])])])))
                        ]))
                      ],
                        prim ("cons", [
                          prim ("$apply", [C.Var 14, app (C.Var 19, [C.Var 18])]),
                          app (C.Var 17, [app (C.Var 21, [C.Var 18])])
                        ]))))
            ]))], app (C.Var 17, [prim ("cons", [C.Var 15, C.Var 16])])))
        ])

      val forEachLam =
        lam (6, "for-each", [
          (C.Fixed 2, [30, 31],
            C.LetrecStar ([(32, lam (7, "fe-go", [
              (C.Fixed 1, [33],
                C.If (prim ("null?", [C.Var 33]),
                      C.Lit C.CVoid,
                      C.Begin [
                        app (C.Var 30, [prim ("car", [C.Var 33])]),
                        app (C.Var 32, [prim ("cdr", [C.Var 33])])
                      ]))
            ]))], app (C.Var 32, [C.Var 31])))
        ])

      val filterLam =
        lam (8, "filter", [
          (C.Fixed 2, [40, 41],
            C.LetrecStar ([(42, lam (9, "flt-go", [
              (C.Fixed 1, [43],
                C.If (prim ("null?", [C.Var 43]),
                      C.Lit C.CNull,
                      C.If (app (C.Var 40, [prim ("car", [C.Var 43])]),
                            prim ("cons", [prim ("car", [C.Var 43]), app (C.Var 42, [prim ("cdr", [C.Var 43])])]),
                            app (C.Var 42, [prim ("cdr", [C.Var 43])]))))
            ]))], app (C.Var 42, [C.Var 41])))
        ])

      val findLam =
        lam (10, "find", [
          (C.Fixed 2, [50, 51],
            C.LetrecStar ([(52, lam (11, "find-go", [
              (C.Fixed 1, [53],
                C.If (prim ("null?", [C.Var 53]),
                      C.Lit (C.CBool false),
                      C.If (app (C.Var 50, [prim ("car", [C.Var 53])]),
                            prim ("car", [C.Var 53]),
                            app (C.Var 52, [prim ("cdr", [C.Var 53])]))))
            ]))], app (C.Var 52, [C.Var 51])))
        ])

      val forAllLam =
        lam (12, "for-all", [
          (C.Fixed 2, [60, 61],
            C.LetrecStar ([(62, lam (13, "fa-go", [
              (C.Fixed 1, [63],
                C.If (prim ("null?", [C.Var 63]),
                      C.Lit (C.CBool true),
                      C.If (app (C.Var 60, [prim ("car", [C.Var 63])]),
                            app (C.Var 62, [prim ("cdr", [C.Var 63])]),
                            C.Lit (C.CBool false))))
            ]))], app (C.Var 62, [C.Var 61])))
        ])

      val existsLam =
        lam (14, "exists", [
          (C.Fixed 2, [70, 71],
            C.LetrecStar ([(72, lam (15, "ex-go", [
              (C.Fixed 1, [73],
                C.If (prim ("null?", [C.Var 73]),
                      C.Lit (C.CBool false),
                      C.Let ([(74, app (C.Var 70, [prim ("car", [C.Var 73])]))],
                        C.If (C.Var 74, C.Var 74, app (C.Var 72, [prim ("cdr", [C.Var 73])])))))
            ]))], app (C.Var 72, [C.Var 71])))
        ])

      val foldLeftLam =
        lam (16, "fold-left", [
          (C.Fixed 3, [80, 81, 82],
            C.LetrecStar ([(83, lam (17, "fl-go", [
              (C.Fixed 2, [84, 85],
                C.If (prim ("null?", [C.Var 85]),
                      C.Var 84,
                      app (C.Var 83, [app (C.Var 80, [C.Var 84, prim ("car", [C.Var 85])]),
                                      prim ("cdr", [C.Var 85])])))
            ]))], app (C.Var 83, [C.Var 81, C.Var 82])))
        ])

      val foldRightLam =
        lam (18, "fold-right", [
          (C.Fixed 3, [90, 91, 92],
            C.LetrecStar ([(93, lam (19, "fr-go", [
              (C.Fixed 1, [94],
                C.If (prim ("null?", [C.Var 94]),
                      C.Var 91,
                      app (C.Var 90, [prim ("car", [C.Var 94]),
                                      app (C.Var 93, [prim ("cdr", [C.Var 94])])])))
            ]))], app (C.Var 93, [C.Var 92])))
        ])

      val valuesLam =
        lam (20, "values", [
          (C.AtLeast 0, [100], prim ("$apply", [lam (21, "val-inner", [
            (C.Fixed 0, [], C.Values []),
            (C.Fixed 1, [101], C.Var 101),
            (C.Fixed 2, [102, 103], C.Values [C.Var 102, C.Var 103]),
            (C.Fixed 3, [104, 105, 106], C.Values [C.Var 104, C.Var 105, C.Var 106]),
            (C.Fixed 4, [107, 108, 109, 110], C.Values [C.Var 107, C.Var 108, C.Var 109, C.Var 110])
          ]), C.Var 100]))
        ])

      val cwvLam =
        lam (22, "call-with-values", [
          (C.Fixed 2, [111, 112], C.CallWithValues (C.Var 111, C.Var 112, sp))
        ])

      val bindings = [
        ("map", map1Lam),
        ("for-each", forEachLam),
        ("filter", filterLam),
        ("find", findLam),
        ("for-all", forAllLam),
        ("exists", existsLam),
        ("fold-left", foldLeftLam),
        ("fold-right", foldRightLam),
        ("values", valuesLam),
        ("call-with-values", cwvLam)
      ]
    in
      {
        globals = List.map (fn (nm, _) => (expandLib, slotOf nm, nm)) bindings,
        init = C.Begin (List.map (fn (nm, e) => C.SetGlobal (expandLib, slotOf nm, e)) bindings)
      }
    end

  fun makeCtx (cfg : D.config) : expand_ctx =
    let
      val scopeGen = Sc.newGen 1
      val callStack : int list ref = ref []
      val callIdGen = ref 1
      val contStacks : int list IntMap.map ref = ref IntMap.empty
      val activeEnvRef : (table * int) option ref = ref NONE
      val baseHooks = I.defaultRuntimeHooks ()
      val guardedHooks : I.runtime_hooks = {
        getWinders = #getWinders baseHooks,
        setWinders = #setWinders baseHooks,
        getHandlers = #getHandlers baseHooks,
        setHandlers = #setHandlers baseHooks,
        getParams = #getParams baseHooks,
        setParams = #setParams baseHooks,
        reifyCont = fn r =>
          let
            val c = #reifyCont baseHooks r
            val () =
              case c of
                I.VCont (I.KReified {uid, ...}) =>
                  contStacks := IntMap.insert (!contStacks, uid, !callStack)
              | _ => ()
          in
            c
          end,
        invokeCont = fn (cVal, argVal) =>
          (case cVal of
             I.VCont (I.KReified {uid, ...}) =>
               (case IntMap.find (!contStacks, uid) of
                  SOME saved =>
                    if saved = !callStack then #invokeCont baseHooks (cVal, argVal)
                    else SOME (I.Uncaught (strToVal "syntax-violation: call/cc cannot cross macro expansion boundary"))
                | NONE => #invokeCont baseHooks (cVal, argVal))
           | _ => #invokeCont baseHooks (cVal, argVal)),
        liftCont = #liftCont baseHooks
      }
      val extraPrims = buildExpandExtraPrims (cfg, scopeGen, activeEnvRef)
      val preludeProg = buildExpandHofPrelude ()
      val allExtraGlobals =
        List.map (fn (nm, slot) => (expandLib, slot, nm)) expandPrimitivesList @
        List.map (fn (nm, _) => (expandLib, Option.valOf (StringMap.find (corePrimSlotMap, nm)), nm)) coreRuntimePrims
      val initProg : C.program = {
        globals = allExtraGlobals,
        init = #init preludeProg
      }
      val vmCfg : I.config = {
        steps = NONE,
        debug = I.defaultDebugHooks,
        extraPrims = extraPrims,
        applyOpaque = NONE
      }
      val vm = I.createWithHooks (initProg, vmCfg, guardedHooks)
      val primUid = ref 1
      fun regP (nm, slot) =
        let val u = !primUid in
          primUid := u + 1;
          I.setGlobal (vm, expandLib, slot, I.VProc (I.PPrim (u, nm)))
        end
      val () = List.app regP expandPrimitivesList
      val () = List.app (fn (nm, _) =>
        regP (nm, Option.valOf (StringMap.find (corePrimSlotMap, nm)))) coreRuntimePrims
      val () =
        case I.run vm of
          I.Done _ => ()
        | I.Uncaught v => fail (S.noSpan, "expander prelude init failed: " ^ I.valueToString v)
        | I.StepLimit => fail (S.noSpan, "expander prelude init step limit")
    in
      {
        cfg = cfg,
        scopeGen = scopeGen,
        stampGen = ref 1,
        lamIdGen = ref 1,
        bindIdGen = ref 1,
        macros = DynArray.new (32, MacroEntry {
          id = ~1,
          isVarTrans = false,
          proc = I.VVoid,
          program = {globals = [], init = C.Lit C.CVoid},
          scopesUsed = []
        }),
        vm = vm,
        callStack = callStack,
        callIdGen = callIdGen,
        activeEnvRef = activeEnvRef,
        strict = true
      }
    end

  fun runInVm (ctx : expand_ctx, sp : S.span, tbl : table, phase : int, prog : C.program) : I.value =
    let
      val cid = !(#callIdGen ctx)
      val () = #callIdGen ctx := cid + 1
      val prevStack = !(#callStack ctx)
      val prevEnv = !(#activeEnvRef ctx)
      val () = #callStack ctx := cid :: prevStack
      val () = #activeEnvRef ctx := SOME (tbl, phase)
      val out =
        (I.loadProgram (#vm ctx, prog))
        handle ex => (
          #callStack ctx := prevStack;
          #activeEnvRef ctx := prevEnv;
          raise ex
        )
      val () = #callStack ctx := prevStack
      val () = #activeEnvRef ctx := prevEnv
    in
      case out of
        I.Done v => v
      | I.Uncaught v => fail (sp, valToStr v)
      | I.StepLimit => fail (sp, "transformer step limit exceeded")
    end

  fun applyTransformerInVm (ctx : expand_ctx, sp : S.span, tbl : table, phase : int, proc : I.value, arg : Stx.stx) : Stx.stx =
    let
      val cid = !(#callIdGen ctx)
      val () = #callIdGen ctx := cid + 1
      val prevStack = !(#callStack ctx)
      val prevEnv = !(#activeEnvRef ctx)
      val () = #callStack ctx := cid :: prevStack
      val () = #activeEnvRef ctx := SOME (tbl, phase)
      val out =
        (I.apply (#vm ctx, proc, [I.VOpaque (EStx arg)]))
        handle ex => (
          #callStack ctx := prevStack;
          #activeEnvRef ctx := prevEnv;
          raise ex
        )
      val () = #callStack ctx := prevStack
      val () = #activeEnvRef ctx := prevEnv
    in
      case out of
        I.Done (I.VOpaque (EStx s)) => s
      | I.Done other => fail (sp, "macro transformer did not return a syntax object: " ^ I.valueToString other)
      | I.Uncaught v => fail (sp, valToStr v)
      | I.StepLimit => fail (sp, "macro transformer step limit exceeded")
    end

  (* ---- Eta wrappers for PrimOps used in value position ---- *)

  fun primValWrapper (ctx : expand_ctx, nm : string, arity : C.prim_arity, sp : S.span) : C.core_exp =
    let
      val csp = toCoreSpan sp
      fun makeClause n =
        let val ps = List.tabulate (n, fn _ => freshStamp ctx) in
          (C.Fixed n, ps, C.PrimOp (nm, List.map C.Var ps, csp))
        end
      val clauses =
        case arity of
          C.PrimExact n => [makeClause n]
        | C.PrimRange (lo, hi) =>
            List.tabulate (hi - lo + 1, fn i => makeClause (lo + i))
        | C.PrimAtLeast n =>
            let
              val fixedCounts = List.tabulate (Int.max (0, 7 - n), fn i => n + i)
              val fixedClauses = List.map makeClause fixedCounts
              val reqParams = List.tabulate (n, fn _ => freshStamp ctx)
              val restParam = freshStamp ctx
              val loopVar = freshStamp ctx
              val foldSupported =
                nm = "+" orelse nm = "*" orelse nm = "list" orelse nm = "append"
                orelse nm = "string-append" orelse nm = "vector"
              val varClause =
                if nm = "list" andalso n = 0 then
                  (C.AtLeast 0, [restParam], C.Var restParam)
                else if (nm = "+" orelse nm = "*") andalso n = 0 then
                  let
                    val acc = freshStamp ctx
                    val xs = freshStamp ctx
                    val unitLit = C.Lit (C.CInt (IntInf.fromInt (if nm = "+" then 0 else 1)))
                  in
                    (C.AtLeast 0, [restParam],
                      C.LetrecStar ([(loopVar, C.Lam {
                        id = freshLamId ctx,
                        name = SOME (nm ^ "-fold"),
                        span = csp,
                        clauses = [(C.Fixed 2, [acc, xs],
                          C.If (C.PrimOp ("null?", [C.Var xs], csp),
                                C.Var acc,
                                C.App (C.Var loopVar, [
                                  C.PrimOp (nm, [C.Var acc, C.PrimOp ("car", [C.Var xs], csp)], csp),
                                  C.PrimOp ("cdr", [C.Var xs], csp)
                                ], csp)))]
                      })], C.App (C.Var loopVar, [unitLit, C.Var restParam], csp)))
                  end
                else if nm = "append" andalso n = 0 then
                  let
                    val xs = freshStamp ctx
                  in
                    (C.AtLeast 0, [restParam],
                      C.LetrecStar ([(loopVar, C.Lam {
                        id = freshLamId ctx,
                        name = SOME "append-fold",
                        span = csp,
                        clauses = [(C.Fixed 1, [xs],
                          C.If (C.PrimOp ("null?", [C.Var xs], csp),
                                C.Lit C.CNull,
                                C.If (C.PrimOp ("null?", [C.PrimOp ("cdr", [C.Var xs], csp)], csp),
                                      C.PrimOp ("car", [C.Var xs], csp),
                                      C.PrimOp ("append", [
                                        C.PrimOp ("car", [C.Var xs], csp),
                                        C.App (C.Var loopVar, [C.PrimOp ("cdr", [C.Var xs], csp)], csp)
                                      ], csp))))]
                      })], C.App (C.Var loopVar, [C.Var restParam], csp)))
                  end
                else if nm = "string-append" andalso n = 0 then
                  let
                    val acc = freshStamp ctx
                    val xs = freshStamp ctx
                  in
                    (C.AtLeast 0, [restParam],
                      C.LetrecStar ([(loopVar, C.Lam {
                        id = freshLamId ctx,
                        name = SOME "strapp-fold",
                        span = csp,
                        clauses = [(C.Fixed 2, [acc, xs],
                          C.If (C.PrimOp ("null?", [C.Var xs], csp),
                                C.Var acc,
                                C.App (C.Var loopVar, [
                                  C.PrimOp ("string-append", [C.Var acc, C.PrimOp ("car", [C.Var xs], csp)], csp),
                                  C.PrimOp ("cdr", [C.Var xs], csp)
                                ], csp)))]
                      })], C.App (C.Var loopVar, [C.Lit (C.CStr ""), C.Var restParam], csp)))
                  end
                else if nm = "vector" andalso n = 0 then
                  let
                    val vecVar = freshStamp ctx
                    val idxVar = freshStamp ctx
                    val xsVar = freshStamp ctx
                  in
                    (C.AtLeast 0, [restParam],
                      C.Let ([(vecVar, C.PrimOp ("make-vector", [C.PrimOp ("length", [C.Var restParam], csp)], csp))],
                        C.LetrecStar ([(loopVar, C.Lam {
                          id = freshLamId ctx,
                          name = SOME "vector-fold",
                          span = csp,
                          clauses = [(C.Fixed 2, [idxVar, xsVar],
                            C.If (C.PrimOp ("null?", [C.Var xsVar], csp),
                                  C.Var vecVar,
                                  C.Begin [
                                    C.PrimOp ("vector-set!", [C.Var vecVar, C.Var idxVar, C.PrimOp ("car", [C.Var xsVar], csp)], csp),
                                    C.App (C.Var loopVar, [
                                      C.PrimOp ("+", [C.Var idxVar, C.Lit (C.CInt 1)], csp),
                                      C.PrimOp ("cdr", [C.Var xsVar], csp)
                                    ], csp)
                                  ]))]
                        })], C.App (C.Var loopVar, [C.Lit (C.CInt 0), C.Var restParam], csp))))
                  end
                else if nm = "apply" andalso n = 2 then
                  (C.AtLeast 2, reqParams @ [restParam],
                    C.PrimOp ("apply", List.map C.Var (reqParams @ [restParam]), csp))
                else
                  let val _ = foldSupported in
                    (C.AtLeast n, reqParams @ [restParam],
                      C.PrimOp ("$error", [C.Lit (C.CStr ("too many arguments to primitive " ^ nm))], csp))
                  end
            in
              fixedClauses @ [varClause]
            end
    in
      C.Lam {
        id = freshLamId ctx,
        name = SOME nm,
        clauses = clauses,
        span = csp
      }
    end

  (* ---- Initial dialect environments ---- *)

  fun addBindings (ctx : expand_ctx, tbl : table, imported : bool, items : (string * int * binding_kind) list) : table =
    List.foldl (fn ((nm, ph, kind), acc) =>
      tableInsert (acc, nm, ph, Sc.empty, {id = freshBindId ctx, kind = kind, imported = imported}))
      tbl items

  val commonCoreForms : string list = [
    "quote", "lambda", "if", "set!", "begin",
    "cond", "case", "and", "or", "let", "let*", "letrec",
    "do", "quasiquote", "unquote", "unquote-splicing",
    "define", "else", "=>"
  ]

  val r5rsExtraCoreForms : string list = [
    "define-syntax", "let-syntax", "letrec-syntax",
    "syntax-rules", "...",
    "values", "call-with-values", "dynamic-wind",
    "call/cc", "call-with-current-continuation",
    "delay", "force"
  ]

  val r7rsExtraCoreForms : string list = [
    "define-syntax", "let-syntax", "letrec-syntax",
    "syntax-rules", "...", "_", "syntax-error",
    "letrec*", "case-lambda", "let-values", "let*-values", "define-values",
    "when", "unless", "guard", "cond-expand",
    "values", "call-with-values", "dynamic-wind",
    "with-exception-handler", "raise", "raise-continuable",
    "call/cc", "call-with-current-continuation",
    "delay", "force"
  ]

  val r6rsPhase0Forms : string list = [
    "quote", "lambda", "case-lambda", "if", "set!", "begin",
    "cond", "case", "and", "or", "when", "unless",
    "let", "let*", "letrec", "letrec*", "let-values", "let*-values",
    "do", "quasiquote", "unquote", "unquote-splicing",
    "define", "define-syntax", "let-syntax", "letrec-syntax",
    "else", "=>", "assert", "guard",
    "values", "call-with-values", "dynamic-wind",
    "with-exception-handler", "raise", "raise-continuable",
    "call/cc", "call-with-current-continuation"
  ]

  val r6rsBasePhase1Forms : string list = [
    "syntax-rules", "identifier-syntax", "...", "_", "set!"
  ]

  val r6rsSyntaxCaseForms : string list = [
    "syntax-case", "syntax", "quasisyntax", "unsyntax", "unsyntax-splicing",
    "with-syntax", "syntax-violation"
  ]

  fun initialTable (ctx : expand_ctx, cfg : D.config) : table =
    let
      val std = #std cfg
      val primBinds =
        List.map (fn (nm, ar) => (nm, 0, BindPrim (nm, ar))) (runtimePrimsForStd std)
      val coreBinds0 =
        List.map (fn nm => (nm, 0, BindCore nm)) commonCoreForms
      val extra0 =
        case std of
          D.Ieee1178 =>
            List.map (fn nm => (nm, 0, BindCore nm)) ["call/cc", "call-with-current-continuation"]
        | D.R4rs =>
            let
              val base = List.map (fn nm => (nm, 0, BindCore nm))
                           ["call/cc", "call-with-current-continuation", "delay", "force"]
            in
              if #r4rsMacros (#exts cfg) then
                base @ List.map (fn nm => (nm, 0, BindCore nm))
                         ["define-syntax", "let-syntax", "letrec-syntax", "syntax-rules", "..."]
              else base
            end
        | D.R5rs =>
            List.map (fn nm => (nm, 0, BindCore nm)) r5rsExtraCoreForms
        | D.R7rsSmall =>
            List.map (fn nm => (nm, 0, BindCore nm)) r7rsExtraCoreForms
        | D.R6rs =>
            List.map (fn nm => (nm, 0, BindCore nm)) r6rsPhase0Forms

      (* In R5RS / R7RS / R4RS-macros, transformer RHSs are `syntax-rules` at phase 1 *)
      val phase1Binds =
        case std of
          D.Ieee1178 => []
        | D.R4rs =>
            if #r4rsMacros (#exts cfg) then
              List.map (fn nm => (nm, 1, BindCore nm)) ["syntax-rules", "..."]
            else []
        | D.R5rs =>
            List.map (fn nm => (nm, 1, BindCore nm)) ["syntax-rules", "..."]
        | D.R7rsSmall =>
            List.map (fn nm => (nm, 1, BindCore nm)) ["syntax-rules", "...", "_"]
        | D.R6rs =>
            (* Full composite `(rnrs)` + `(rnrs syntax-case)` at phase 1 *)
            List.map (fn nm => (nm, 1, BindCore nm))
              (r6rsPhase0Forms @ r6rsBasePhase1Forms @ r6rsSyntaxCaseForms) @
            List.map (fn (nm, ar) => (nm, 1, BindPrim (nm, ar))) coreRuntimePrims @
            List.map (fn (nm, _) =>
              let val slot = Option.valOf (lookupExpandGlobalSlot nm) in
                (nm, 1, BindGlobal (expandLib, slot, nm))
              end) expandPrimitivesList @
            (* Also bind syntax-case forms at phase 2 for macro-generating macros *)
            List.map (fn nm => (nm, 2, BindCore nm))
              (r6rsPhase0Forms @ r6rsBasePhase1Forms @ r6rsSyntaxCaseForms) @
            List.map (fn (nm, ar) => (nm, 2, BindPrim (nm, ar))) coreRuntimePrims @
            List.map (fn (nm, _) =>
              let val slot = Option.valOf (lookupExpandGlobalSlot nm) in
                (nm, 2, BindGlobal (expandLib, slot, nm))
              end) expandPrimitivesList
    in
      addBindings (ctx, StringMap.empty, true, coreBinds0 @ extra0 @ primBinds @ phase1Binds)
    end

  fun emptyEnv (cfg : D.config) : env =
    {ctx = makeCtx cfg, table = StringMap.empty, maxImpScope = 0}

  fun initialEnv (cfg : D.config) : env =
    let
      val ctx = makeCtx cfg
    in
      {ctx = ctx, table = initialTable (ctx, cfg), maxImpScope = 0}
    end

  fun r6rsBaseOnlyEnv (phasing : D.phasing) : env =
    let
      val cfg : D.config = {std = D.R6rs, phasing = phasing, exts = D.emptyExts}
      val ctx = makeCtx cfg
      val p0 =
        List.map (fn nm => (nm, 0, BindCore nm)) r6rsPhase0Forms @
        List.map (fn (nm, ar) => (nm, 0, BindPrim (nm, ar))) coreRuntimePrims
      val p1 =
        List.map (fn nm => (nm, 1, BindCore nm)) r6rsBasePhase1Forms
    in
      {ctx = ctx, table = addBindings (ctx, StringMap.empty, true, p0 @ p1), maxImpScope = 0}
    end

  fun r6rsCoreExports () : exported_binding list =
    List.map (fn nm => {name = nm, phase = 0, scopes = Sc.empty, target = ExpCore nm}) r6rsPhase0Forms @
    List.map (fn (nm, ar) => {name = nm, phase = 0, scopes = Sc.empty, target = ExpPrim (nm, ar)}) coreRuntimePrims

  fun r6rsSyntaxCaseExports () : exported_binding list =
    let
      val scNames = [
        "identifier?", "bound-identifier=?", "free-identifier=?",
        "syntax->datum", "datum->syntax", "generate-temporaries",
        "make-variable-transformer", "syntax-violation"
      ]
    in
      List.map (fn nm => {name = nm, phase = 0, scopes = Sc.empty, target = ExpCore nm})
        (r6rsSyntaxCaseForms @ ["syntax-rules", "identifier-syntax", "...", "_", "set!"]) @
      List.map (fn nm =>
        let val slot = Option.valOf (lookupExpandGlobalSlot nm) in
          {name = nm, phase = 0, scopes = Sc.empty, target = ExpGlobal (expandLib, slot, nm)}
        end) scNames
    end

  fun bindGlobal ({ctx, table, maxImpScope} : env, name : string, phase : int, scs : Sc.t, lib : C.lib_ref, slot : int) : env =
    let
      val b : binding = {id = freshBindId ctx, kind = BindGlobal (lib, slot, name), imported = true}
      val tbl' = tableInsert (table, name, phase, scs, b)
      val maxS = case Sc.maxScope scs of SOME s => Int.max (maxImpScope, s) | NONE => maxImpScope
    in
      {ctx = ctx, table = tbl', maxImpScope = maxS}
    end

  fun importBindings ({ctx, table, maxImpScope} : env, bs : exported_binding list, phaseShift : int) : env =
    let
      fun step ({name, phase, scopes, target}, (tbl, maxS)) =
        let
          val ph' = phase + phaseShift
          val maxS' = case Sc.maxScope scopes of SOME s => Int.max (maxS, s) | NONE => maxS
          val kind =
            case target of
              ExpGlobal (lib, slot, orig) => BindGlobal (lib, slot, orig)
            | ExpPrim (nm, ar) => BindPrim (nm, ar)
            | ExpCore nm => BindCore nm
            | ExpMacro {id = _, isVarTrans, transformer, scopesUsed} =>
                let
                  val rawVal = runInVm (ctx, S.noSpan, tbl, ph' + 1, transformer)
                  val proc =
                    case rawVal of
                      I.VOpaque (EVarTrans p) => p
                    | I.VProc _ => rawVal
                    | _ => fail (S.noSpan, "imported transformer for " ^ name ^ " did not return a procedure")
                  val mid = DynArray.length (#macros ctx)
                  val entry = MacroEntry {
                    id = mid,
                    isVarTrans = isVarTrans,
                    proc = proc,
                    program = transformer,
                    scopesUsed = scopesUsed
                  }
                  val () = DynArray.push (#macros ctx, entry)
                in
                  BindMacro mid
                end
          val b : binding = {id = freshBindId ctx, kind = kind, imported = true}
          val tbl' = tableInsert (tbl, name, ph', scopes, b)
        in
          (tbl', maxS')
        end
      val (tbl', maxS') = List.foldl step (table, maxImpScope) bs
    in
      {ctx = ctx, table = tbl', maxImpScope = maxS'}
    end

  fun shiftExports (bs : exported_binding list, delta : int) : exported_binding list =
    if delta = 0 then bs
    else
      List.map (fn {name, phase, scopes, target} =>
        {
          name = name,
          phase = phase,
          scopes = Sc.shift (scopes, delta),
          target =
            case target of
              ExpMacro {id, isVarTrans, transformer, scopesUsed} =>
                ExpMacro {
                  id = id,
                  isVarTrans = isVarTrans,
                  transformer = transformer,
                  scopesUsed = List.map (fn sc => Sc.shift (sc, delta)) scopesUsed
                }
            | other => other
        }) bs

  fun maxScope ({ctx, maxImpScope, ...} : env) : Sc.scope =
    Int.max (maxImpScope, Sc.peekNext (#scopeGen ctx) - 1)

  fun exportBindings ({ctx, table, ...} : env, names : string list) : exported_binding list =
    let
      val nameSet = List.foldl (fn (nm, s) => StringSet.add (s, nm)) StringSet.empty names
      fun targetOf (BindGlobal (lib, slot, orig)) = SOME (ExpGlobal (lib, slot, orig))
        | targetOf (BindPrim (nm, ar)) = SOME (ExpPrim (nm, ar))
        | targetOf (BindCore nm) = SOME (ExpCore nm)
        | targetOf (BindMacro mid) =
            let
              val MacroEntry {id, isVarTrans, program, scopesUsed, ...} = DynArray.sub (#macros ctx, mid)
            in
              SOME (ExpMacro {id = id, isVarTrans = isVarTrans, transformer = program, scopesUsed = scopesUsed})
            end
        | targetOf _ = NONE

      val publicExport = not (null names)
      val acc : exported_binding list ref = ref []
      val () =
        StringMap.appi (fn (sym, phMap) =>
          if publicExport andalso not (StringSet.member (nameSet, sym)) then ()
          else
            IntMap.appi (fn (ph, entries) =>
              List.app (fn (scs, b) =>
                case targetOf (#kind b) of
                  SOME tgt =>
                    acc := {name = sym, phase = ph,
                            scopes = if publicExport then Sc.empty else scs,
                            target = tgt} :: !acc
                | NONE => ()
              ) entries
            ) phMap
        ) table
    in
      List.rev (!acc)
    end

  (* ---- Core keyword / literal matching helpers ---- *)

  fun resolveCoreName (ctx : expand_ctx, tbl : table, phase : int, id : Stx.stx) : string option =
    case resolveIdent (tbl, #phasing (#cfg ctx), phase, id) of
      SOME {kind = BindCore kw, ...} => SOME kw
    | _ => NONE

  fun isCoreKw (ctx : expand_ctx, tbl : table, phase : int, id : Stx.stx, want : string) : bool =
    resolveCoreName (ctx, tbl, phase, id) = SOME want

  fun isEllipsisId (ctx : expand_ctx, tbl : table, phase : int, ellipOpt : Stx.stx option, s : Stx.stx) : bool =
    if not (Stx.isIdentifier s) then false
    else
      case ellipOpt of
        NONE => false
      | SOME ellipId => freeIdentifierEqRaw (tbl, #phasing (#cfg ctx), phase, s, ellipId)

  fun isWildcardId (ctx : expand_ctx, tbl : table, phase : int, lits : Stx.stx list, allowWildcardLitOverride : bool, s : Stx.stx) : bool =
    if not (Stx.isIdentifier s) then false
    else
      let
        val std = #std (#cfg ctx)
        val hasWildcard = (std = D.R6rs orelse std = D.R7rsSmall)
        val isUnder =
          case resolveCoreName (ctx, tbl, phase, s) of
            SOME "_" => true
          | NONE => Stx.identName s = SOME "_"
          | _ => false
      in
        if not (hasWildcard andalso isUnder) then false
        else if allowWildcardLitOverride then
          not (List.exists (fn l => freeIdentifierEqRaw (tbl, #phasing (#cfg ctx), phase, l, s)) lits)
        else true
      end

  (* ---- Pattern compilation for syntax-case / syntax-rules ---- *)

  datatype pat_node =
      PWild
    | PVar of int
    | PLit of Stx.stx
    | PAtom of Da.datum
    | PPair of pat_node * pat_node
    | PEllipsis of pat_node list * pat_node * pat_node list * pat_node
    | PVec of pat_node list
    | PVecEllipsis of pat_node list * pat_node * pat_node list

  type pat_var_binding = {
    stx : Stx.stx,
    name : string,
    depth : int,
    slot : int,
    stamp : int
  }

  fun parsePattern (
        ctx : expand_ctx,
        tbl : table,
        phase : int,
        ellipOpt : Stx.stx option,
        lits : Stx.stx list,
        allowWildcardLitOverride : bool,
        patStx : Stx.stx
      ) : pat_node * pat_var_binding list =
    let
      val vars : pat_var_binding list ref = ref []
      val nextSlot = ref 0

      fun addVar (id : Stx.stx, depth : int) : int =
        let val nm = Option.valOf (Stx.identName id) in
          if List.exists (fn vb => Stx.boundIdentifierEq (#stx vb, id)) (!vars) then
            fail (Stx.syntaxSourceSpan id, "duplicate pattern variable: " ^ nm)
          else
            let
              val sl = !nextSlot
              val st = freshStamp ctx
            in
              nextSlot := sl + 1;
              vars := {stx = id, name = nm, depth = depth, slot = sl, stamp = st} :: !vars;
              sl
            end
        end

      fun isLit (id : Stx.stx) : bool =
        List.exists (fn l => freeIdentifierEqRaw (tbl, #phasing (#cfg ctx), phase, l, id)) lits

      fun parse (s : Stx.stx, depth : int) : pat_node =
        if Stx.isIdentifier s then
          if isEllipsisId (ctx, tbl, phase, ellipOpt, s) then
            fail (Stx.syntaxSourceSpan s, "misplaced ellipsis in pattern")
          else if isLit s then
            PLit s
          else if isWildcardId (ctx, tbl, phase, lits, allowWildcardLitOverride, s) then
            PWild
          else
            PVar (addVar (s, depth))
        else
          case Stx.syntaxPair s of
            SOME _ =>
              let
                val (elems, tail) = Stx.syntaxImproperList s
                fun findEllip ([], _, _) = NONE
                  | findEllip ([x], idx, acc) =
                      if isEllipsisId (ctx, tbl, phase, ellipOpt, x) then
                        if idx = 0 then fail (Stx.syntaxSourceSpan x, "misplaced ellipsis at start of pattern")
                        else SOME (List.rev (tl acc), hd acc, [])
                      else NONE
                  | findEllip (x :: rest, idx, acc) =
                      if isEllipsisId (ctx, tbl, phase, ellipOpt, x) then
                        if idx = 0 then fail (Stx.syntaxSourceSpan x, "misplaced ellipsis at start of pattern")
                        else
                          let
                            val () =
                              if List.exists (fn e => isEllipsisId (ctx, tbl, phase, ellipOpt, e)) rest then
                                fail (Stx.syntaxSourceSpan x, "multiple ellipses in single list pattern")
                              else ()
                          in
                            SOME (List.rev (tl acc), hd acc, rest)
                          end
                      else findEllip (rest, idx + 1, x :: acc)
              in
                case findEllip (elems, 0, []) of
                  NONE =>
                    let
                      val tailPat = parse (tail, depth)
                    in
                      List.foldr (fn (e, acc) => PPair (parse (e, depth), acc)) tailPat elems
                    end
                | SOME (pref, rep, suf) =>
                    let
                      val prefPats = List.map (fn e => parse (e, depth)) pref
                      val repPat = parse (rep, depth + 1)
                      val sufPats = List.map (fn e => parse (e, depth)) suf
                      val tailPat = parse (tail, depth)
                    in
                      PEllipsis (prefPats, repPat, sufPats, tailPat)
                    end
              end
          | NONE =>
              case Stx.syntaxVector s of
                SOME vec =>
                  let
                    val elems = Vector.foldr op:: [] vec
                    fun findEllip ([], _, _) = NONE
                      | findEllip (x :: rest, idx, acc) =
                          if isEllipsisId (ctx, tbl, phase, ellipOpt, x) then
                            if idx = 0 then fail (Stx.syntaxSourceSpan x, "misplaced ellipsis at start of vector pattern")
                            else if List.exists (fn e => isEllipsisId (ctx, tbl, phase, ellipOpt, e)) rest then
                              fail (Stx.syntaxSourceSpan x, "multiple ellipses in vector pattern")
                            else SOME (List.rev (tl acc), hd acc, rest)
                          else findEllip (rest, idx + 1, x :: acc)
                  in
                    case findEllip (elems, 0, []) of
                      NONE => PVec (List.map (fn e => parse (e, depth)) elems)
                    | SOME (pref, rep, suf) =>
                        PVecEllipsis (
                          List.map (fn e => parse (e, depth)) pref,
                          parse (rep, depth + 1),
                          List.map (fn e => parse (e, depth)) suf
                        )
                  end
              | NONE => PAtom (Stx.syntaxToDatum s)

      val node = parse (patStx, 0)
      val sortedVars = List.rev (!vars)
    in
      (node, sortedVars)
    end

  (* Emit a `ScmCore.core_exp` that builds a constant `Stx.stx` at runtime in `ScmInterp` *)
  fun emitStxConst (sp : S.span, s : Stx.stx) : C.core_exp =
    let
      val csp = toCoreSpan sp
      fun spanArgs sp0 =
        let val p = #start sp0 in
          [C.Lit (C.CStr (#file p)),
           C.Lit (C.CInt (IntInf.fromInt (#line p))),
           C.Lit (C.CInt (IntInf.fromInt (#col p)))]
        end
      fun build x =
        case Stx.identName x of
          SOME nm =>
            let
              val scs = Option.valOf (Stx.identScopes x)
              val scDatum =
                List.foldr (fn (sc, acc) => C.CPair (C.CInt (IntInf.fromInt sc), acc))
                           C.CNull (Sc.toList scs)
            in
              C.App (expandSlotRef "$stx-mk-id",
                     [C.Lit (C.CSym nm), C.Lit scDatum] @ spanArgs (Stx.syntaxSourceSpan x),
                     csp)
            end
        | NONE =>
            case Stx.syntaxPair x of
              SOME (a, d) =>
                C.App (expandSlotRef "$stx-mk-pair",
                       [build a, build d] @ spanArgs (Stx.syntaxSourceSpan x),
                       csp)
            | NONE =>
                case Stx.syntaxVector x of
                  SOME v =>
                    let
                      val elemExps = Vector.foldr (fn (e, acc) => build e :: acc) [] v
                      val listExp = C.PrimOp ("list", elemExps, csp)
                    in
                      C.App (expandSlotRef "$stx-mk-vec",
                             [listExp] @ spanArgs (Stx.syntaxSourceSpan x),
                             csp)
                    end
                | NONE =>
                    let val xsp = Stx.syntaxSourceSpan x in
                      C.App (expandSlotRef "$stx-mk-atom",
                             [C.Lit (datumToConst (xsp, Stx.syntaxToDatum x))] @ spanArgs xsp,
                             csp)
                    end
    in
      build s
    end

  (* Collect all `slot` indices referenced inside a `pat_node` *)
  fun patSlots (p : pat_node) : int list =
    case p of
      PWild => []
    | PVar sl => [sl]
    | PLit _ => []
    | PAtom _ => []
    | PPair (a, d) => patSlots a @ patSlots d
    | PEllipsis (pref, rep, suf, tail) =>
        List.concat (List.map patSlots pref) @
        patSlots rep @
        List.concat (List.map patSlots suf) @
        patSlots tail
    | PVec ps => List.concat (List.map patSlots ps)
    | PVecEllipsis (pref, rep, suf) =>
        List.concat (List.map patSlots pref) @
        patSlots rep @
        List.concat (List.map patSlots suf)

  (* Compile a `pat_node` into a `ScmCore.core_exp` returning `#f` on mismatch
     or a Scheme list of length `numSlots` (ordered by slot 0..numSlots-1) on success. *)
  fun compilePatternMatcher (ctx : expand_ctx, sp : S.span, pat : pat_node, vars : pat_var_binding list) : C.core_exp =
    let
      val csp = toCoreSpan sp
      val inputParam = freshStamp ctx
      val totalSlots = List.length vars

      (* Compile matching `(subPat, valExp, slotMap, cont)` where `cont : (int * core_exp) list -> core_exp` *)
      fun matchNode (p : pat_node, vExp : C.core_exp, acc : (int * C.core_exp) list, k : (int * C.core_exp) list -> C.core_exp) : C.core_exp =
        case p of
          PWild => k acc
        | PVar sl =>
            let val st = freshStamp ctx in
              C.Let ([(st, vExp)], k ((sl, C.Var st) :: acc))
            end
        | PLit litStx =>
            C.If (C.App (expandSlotRef "$stx-free-id=?", [vExp, emitStxConst (sp, litStx)], csp),
                  k acc,
                  C.Lit (C.CBool false))
        | PAtom d =>
            C.If (C.App (expandSlotRef "$stx-atom=?", [vExp, C.Lit (datumToConst (sp, d))], csp),
                  k acc,
                  C.Lit (C.CBool false))
        | PPair (pa, pd) =>
            let
              val vp = freshStamp ctx
            in
              C.Let ([(vp, vExp)],
                C.If (C.App (expandSlotRef "$stx-pair?", [C.Var vp], csp),
                      matchNode (pa, C.App (expandSlotRef "$stx-car", [C.Var vp], csp), acc, fn acc1 =>
                        matchNode (pd, C.App (expandSlotRef "$stx-cdr", [C.Var vp], csp), acc1, k)),
                      C.Lit (C.CBool false)))
            end
        | PEllipsis (pref, rep, suf, tail) =>
            let
              fun matchPref ([], curExp, acc0) =
                    let
                      val sufLen = List.length suf
                      val splitVar = freshStamp ctx
                      val repListVar = freshStamp ctx
                      val restStxVar = freshStamp ctx
                      val repSlots = patSlots rep
                      val repItemVar = freshStamp ctx
                      val repFn =
                        C.Lam {
                          id = freshLamId ctx,
                          name = SOME "pat-rep",
                          span = csp,
                          clauses = [(C.Fixed 1, [repItemVar],
                            matchNode (rep, C.Var repItemVar, [], fn repAcc =>
                              C.PrimOp ("list",
                                List.map (fn sl =>
                                  case List.find (fn (s, _) => s = sl) repAcc of
                                    SOME (_, e) => e
                                  | NONE => C.Lit C.CNull) repSlots,
                                csp)))]
                        }
                      val rowsVar = freshStamp ctx
                      val colsVar = freshStamp ctx
                      val nRepSlots = List.length repSlots

                      fun matchSuf ([], tailExp, acc1) =
                            matchNode (tail, tailExp, acc1, k)
                        | matchSuf (sp1 :: srest, listExp, acc1) =
                            let val lv = freshStamp ctx in
                              C.Let ([(lv, listExp)],
                                C.If (C.App (expandSlotRef "$stx-pair?", [C.Var lv], csp),
                                      matchNode (sp1, C.App (expandSlotRef "$stx-car", [C.Var lv], csp), acc1, fn acc2 =>
                                        matchSuf (srest, C.App (expandSlotRef "$stx-cdr", [C.Var lv], csp), acc2)),
                                      C.Lit (C.CBool false)))
                            end

                      fun bindCols ([], _, acc1) = matchSuf (suf, C.Var restStxVar, acc1)
                        | bindCols (sl :: sls, idx, acc1) =
                            let
                              val cv = freshStamp ctx
                              fun nthCol (0, e) = C.PrimOp ("car", [e], csp)
                                | nthCol (n, e) = nthCol (n - 1, C.PrimOp ("cdr", [e], csp))
                            in
                              C.Let ([(cv, nthCol (idx, C.Var colsVar))],
                                bindCols (sls, idx + 1, (sl, C.Var cv) :: acc1))
                            end
                    in
                      C.Let ([(splitVar, C.App (expandSlotRef "$stx-split-ellipsis",
                                         [curExp, C.Lit (C.CInt (IntInf.fromInt sufLen))], csp))],
                        C.If (C.Var splitVar,
                              C.Let ([
                                (repListVar, C.PrimOp ("car", [C.Var splitVar], csp)),
                                (restStxVar, C.PrimOp ("cdr", [C.Var splitVar], csp))
                              ],
                                C.Let ([(rowsVar, C.App (expandSlotRef "map", [repFn, C.Var repListVar], csp))],
                                  C.If (C.App (expandSlotRef "for-all", [
                                          C.Lam {id = freshLamId ctx, name = NONE, span = csp,
                                                 clauses = [(C.Fixed 1, [freshStamp ctx],
                                                   C.Var (freshStamp ctx))]}, (* replaced below *)
                                          C.Lit C.CNull
                                        ], csp),
                                        C.Lit (C.CBool false),
                                        C.Lit (C.CBool false)))),
                              C.Lit (C.CBool false)))
                    end
                | matchPref (p1 :: prest, curExp, acc0) =
                    let val cv = freshStamp ctx in
                      C.Let ([(cv, curExp)],
                        C.If (C.App (expandSlotRef "$stx-pair?", [C.Var cv], csp),
                              matchNode (p1, C.App (expandSlotRef "$stx-car", [C.Var cv], csp), acc0, fn acc1 =>
                                matchPref (prest, C.App (expandSlotRef "$stx-cdr", [C.Var cv], csp), acc1)),
                              C.Lit (C.CBool false)))
                    end
              (* Rebuild PEllipsis cleanly without dummy placeholder *)
              fun matchPrefClean ([], curExp, acc0) =
                    let
                      val sufLen = List.length suf
                      val splitVar = freshStamp ctx
                      val repListVar = freshStamp ctx
                      val restStxVar = freshStamp ctx
                      val repSlots = patSlots rep
                      val repItemVar = freshStamp ctx
                      val repFn =
                        C.Lam {
                          id = freshLamId ctx,
                          name = SOME "pat-rep",
                          span = csp,
                          clauses = [(C.Fixed 1, [repItemVar],
                            matchNode (rep, C.Var repItemVar, [], fn repAcc =>
                              C.PrimOp ("list",
                                List.map (fn sl =>
                                  case List.find (fn (s, _) => s = sl) repAcc of
                                    SOME (_, e) => e
                                  | NONE => C.Lit C.CNull) repSlots,
                                csp)))]
                        }
                      val rowsVar = freshStamp ctx
                      val colsVar = freshStamp ctx
                      val nRepSlots = List.length repSlots
                      val rowCheckParam = freshStamp ctx
                      val idPred =
                        C.Lam {
                          id = freshLamId ctx,
                          name = NONE,
                          span = csp,
                          clauses = [(C.Fixed 1, [rowCheckParam], C.Var rowCheckParam)]
                        }

                      fun matchSuf ([], tailExp, acc1) =
                            matchNode (tail, tailExp, acc1, k)
                        | matchSuf (sp1 :: srest, listExp, acc1) =
                            let val lv = freshStamp ctx in
                              C.Let ([(lv, listExp)],
                                C.If (C.App (expandSlotRef "$stx-pair?", [C.Var lv], csp),
                                      matchNode (sp1, C.App (expandSlotRef "$stx-car", [C.Var lv], csp), acc1, fn acc2 =>
                                        matchSuf (srest, C.App (expandSlotRef "$stx-cdr", [C.Var lv], csp), acc2)),
                                      C.Lit (C.CBool false)))
                            end

                      fun bindCols ([], _, acc1) = matchSuf (suf, C.Var restStxVar, acc1)
                        | bindCols (sl :: sls, idx, acc1) =
                            let
                              val cv = freshStamp ctx
                              fun nthCol (0, e) = C.PrimOp ("car", [e], csp)
                                | nthCol (n, e) = nthCol (n - 1, C.PrimOp ("cdr", [e], csp))
                            in
                              C.Let ([(cv, nthCol (idx, C.Var colsVar))],
                                bindCols (sls, idx + 1, (sl, C.Var cv) :: acc1))
                            end
                    in
                      C.Let ([(splitVar, C.App (expandSlotRef "$stx-split-ellipsis",
                                         [curExp, C.Lit (C.CInt (IntInf.fromInt sufLen))], csp))],
                        C.If (C.Var splitVar,
                              C.Let ([
                                (repListVar, C.PrimOp ("car", [C.Var splitVar], csp)),
                                (restStxVar, C.PrimOp ("cdr", [C.Var splitVar], csp))
                              ],
                                C.Let ([(rowsVar, C.App (expandSlotRef "map", [repFn, C.Var repListVar], csp))],
                                  C.If (C.App (expandSlotRef "for-all", [idPred, C.Var rowsVar], csp),
                                        C.Let ([(colsVar, C.App (expandSlotRef "$stx-transpose",
                                                            [C.Var rowsVar, C.Lit (C.CInt (IntInf.fromInt nRepSlots))], csp))],
                                          bindCols (repSlots, 0, acc0)),
                                        C.Lit (C.CBool false)))),
                              C.Lit (C.CBool false)))
                    end
                | matchPrefClean (p1 :: prest, curExp, acc0) =
                    let val cv = freshStamp ctx in
                      C.Let ([(cv, curExp)],
                        C.If (C.App (expandSlotRef "$stx-pair?", [C.Var cv], csp),
                              matchNode (p1, C.App (expandSlotRef "$stx-car", [C.Var cv], csp), acc0, fn acc1 =>
                                matchPrefClean (prest, C.App (expandSlotRef "$stx-cdr", [C.Var cv], csp), acc1)),
                              C.Lit (C.CBool false)))
                    end
            in
              matchPrefClean (pref, vExp, acc)
            end
        | PVec ps =>
            let
              val lv = freshStamp ctx
              fun matchElems ([], listExp, acc0) =
                    C.If (C.PrimOp ("null?", [listExp], csp),
                          k acc0,
                          C.Lit (C.CBool false))
                | matchElems (p1 :: prest, listExp, acc0) =
                    let val cur = freshStamp ctx in
                      C.Let ([(cur, listExp)],
                        C.If (C.PrimOp ("pair?", [C.Var cur], csp),
                              matchNode (p1, C.PrimOp ("car", [C.Var cur], csp), acc0, fn acc1 =>
                                matchElems (prest, C.PrimOp ("cdr", [C.Var cur], csp), acc1)),
                              C.Lit (C.CBool false)))
                    end
            in
              C.Let ([(lv, C.App (expandSlotRef "$stx-vec->list", [vExp], csp))],
                C.If (C.Var lv,
                      matchElems (ps, C.Var lv, acc),
                      C.Lit (C.CBool false)))
            end
        | PVecEllipsis (pref, rep, suf) =>
            let
              val lv = freshStamp ctx
              val arrListVar = freshStamp ctx
              val lenVar = freshStamp ctx
              val prefLen = List.length pref
              val sufLen = List.length suf
              val minLen = prefLen + sufLen
              fun matchListElems ([], curList, acc0, afterK) = afterK (curList, acc0)
                | matchListElems (p1 :: prest, curList, acc0, afterK) =
                    matchNode (p1, C.PrimOp ("car", [curList], csp), acc0, fn acc1 =>
                      matchListElems (prest, C.PrimOp ("cdr", [curList], csp), acc1, afterK))
              fun dropExp (0, e) = e
                | dropExp (n, e) = dropExp (n - 1, C.PrimOp ("cdr", [e], csp))
            in
              C.Let ([(lv, C.App (expandSlotRef "$stx-vec->list", [vExp], csp))],
                C.If (C.Var lv,
                      C.Let ([(lenVar, C.PrimOp ("length", [C.Var lv], csp))],
                        C.If (C.PrimOp (">=", [C.Var lenVar, C.Lit (C.CInt (IntInf.fromInt minLen))], csp),
                              matchListElems (pref, C.Var lv, acc, fn (afterPref, acc1) =>
                                let
                                  val repCount = freshStamp ctx
                                  val takeFn = freshStamp ctx
                                  val tkN = freshStamp ctx
                                  val tkXs = freshStamp ctx
                                  val repListVar = freshStamp ctx
                                  val sufListVar = freshStamp ctx
                                  val repSlots = patSlots rep
                                  val repItemVar = freshStamp ctx
                                  val repFn =
                                    C.Lam {
                                      id = freshLamId ctx,
                                      name = SOME "vec-rep",
                                      span = csp,
                                      clauses = [(C.Fixed 1, [repItemVar],
                                        matchNode (rep, C.Var repItemVar, [], fn repAcc =>
                                          C.PrimOp ("list",
                                            List.map (fn sl =>
                                              case List.find (fn (s, _) => s = sl) repAcc of
                                                SOME (_, e) => e
                                              | NONE => C.Lit C.CNull) repSlots,
                                            csp)))]
                                    }
                                  val rowsVar = freshStamp ctx
                                  val colsVar = freshStamp ctx
                                  val rowCheckParam = freshStamp ctx
                                  val idPred =
                                    C.Lam {
                                      id = freshLamId ctx,
                                      name = NONE,
                                      span = csp,
                                      clauses = [(C.Fixed 1, [rowCheckParam], C.Var rowCheckParam)]
                                    }
                                  fun bindCols ([], _, acc2) =
                                        matchListElems (suf, C.Var sufListVar, acc2, fn (_, acc3) => k acc3)
                                    | bindCols (sl :: sls, idx, acc2) =
                                        let
                                          val cv = freshStamp ctx
                                          fun nthCol (0, e) = C.PrimOp ("car", [e], csp)
                                            | nthCol (n, e) = nthCol (n - 1, C.PrimOp ("cdr", [e], csp))
                                        in
                                          C.Let ([(cv, nthCol (idx, C.Var colsVar))],
                                            bindCols (sls, idx + 1, (sl, C.Var cv) :: acc2))
                                        end
                                in
                                  C.Let ([(arrListVar, afterPref)],
                                    C.Let ([(repCount, C.PrimOp ("-", [C.Var lenVar, C.Lit (C.CInt (IntInf.fromInt minLen))], csp))],
                                      C.LetrecStar ([(takeFn, C.Lam {
                                        id = freshLamId ctx,
                                        name = SOME "split-vec",
                                        span = csp,
                                        clauses = [(C.Fixed 2, [tkN, tkXs],
                                          C.If (C.PrimOp ("=", [C.Var tkN, C.Lit (C.CInt 0)], csp),
                                                C.PrimOp ("cons", [C.Lit C.CNull, C.Var tkXs], csp),
                                                C.Let ([(freshStamp ctx, C.Lit C.CVoid)],
                                                  let val subRes = freshStamp ctx in
                                                    C.Let ([(subRes, C.App (C.Var takeFn, [
                                                      C.PrimOp ("-", [C.Var tkN, C.Lit (C.CInt 1)], csp),
                                                      C.PrimOp ("cdr", [C.Var tkXs], csp)
                                                    ], csp))],
                                                      C.PrimOp ("cons", [
                                                        C.PrimOp ("cons", [C.PrimOp ("car", [C.Var tkXs], csp),
                                                                           C.PrimOp ("car", [C.Var subRes], csp)], csp),
                                                        C.PrimOp ("cdr", [C.Var subRes], csp)
                                                      ], csp))
                                                  end)))]
                                      })],
                                        let val splitVec = freshStamp ctx in
                                          C.Let ([(splitVec, C.App (C.Var takeFn, [C.Var repCount, C.Var arrListVar], csp))],
                                            C.Let ([
                                              (repListVar, C.PrimOp ("car", [C.Var splitVec], csp)),
                                              (sufListVar, C.PrimOp ("cdr", [C.Var splitVec], csp))
                                            ],
                                              C.Let ([(rowsVar, C.App (expandSlotRef "map", [repFn, C.Var repListVar], csp))],
                                                C.If (C.App (expandSlotRef "for-all", [idPred, C.Var rowsVar], csp),
                                                      C.Let ([(colsVar, C.App (expandSlotRef "$stx-transpose",
                                                                          [C.Var rowsVar, C.Lit (C.CInt (IntInf.fromInt (List.length repSlots)))], csp))],
                                                        bindCols (repSlots, 0, acc1)),
                                                      C.Lit (C.CBool false)))))
                                        end)))
                                end),
                              C.Lit (C.CBool false))),
                      C.Lit (C.CBool false)))
            end

      val bodyExp =
        matchNode (pat, C.Var inputParam, [], fn acc =>
          C.PrimOp ("list",
            List.tabulate (totalSlots, fn sl =>
              case List.find (fn (s, _) => s = sl) acc of
                SOME (_, e) => e
              | NONE => C.Lit C.CNull),
            csp))
    in
      C.Lam {
        id = freshLamId ctx,
        name = SOME "pat-match",
        span = csp,
        clauses = [(C.Fixed 1, [inputParam], bodyExp)]
      }
    end

  (* ---- Main recursive expander ---- *)

  fun expandExpr (
        ctx : expand_ctx,
        tbl : table,
        phase : int,
        stx : Stx.stx
      ) : C.core_exp =
    let
      val sp = Stx.syntaxSourceSpan stx
      val csp = toCoreSpan sp

      fun expandSyntaxRules (ruleStx : Stx.stx) : C.core_exp =
        let
          val rsp = Stx.syntaxSourceSpan ruleStx
          val rcsp = toCoreSpan rsp
          val args =
            case Stx.syntaxList ruleStx of
              SOME (_ :: xs) => xs
            | _ => fail (rsp, "syntax-rules: malformed syntax")
          val (ellipUserOpt, litsStx, rules) =
            case args of
              eId :: litsS :: rs =>
                if Stx.isIdentifier eId then
                  if #std (#cfg ctx) = D.R7rsSmall then (SOME eId, litsS, rs)
                  else fail (Stx.syntaxSourceSpan eId, "syntax-rules: custom ellipsis is only supported in r7rs-small")
                else (NONE, eId, litsS :: rs)
            | _ => fail (rsp, "syntax-rules: expected literals list and rules")

          val lits =
            case Stx.syntaxList litsStx of
              SOME ls =>
                (List.app (fn l =>
                  if Stx.isIdentifier l then ()
                  else fail (Stx.syntaxSourceSpan l, "syntax-rules: literal must be an identifier")) ls;
                 ls)
            | NONE => fail (Stx.syntaxSourceSpan litsStx, "syntax-rules: expected proper list of literals")

          val defaultEllip =
            case ellipUserOpt of
              SOME e => SOME e
            | NONE =>
                let
                  val probe = Stx.makeIdent ("...", Sc.empty, rsp)
                in
                  case resolveCoreName (ctx, tbl, phase, probe) of
                    SOME "..." => SOME probe
                  | _ => SOME (Stx.makeIdent ("...", Sc.empty, rsp))
                end

          val effectiveEllip =
            case defaultEllip of
              NONE => NONE
            | SOME e =>
                if List.exists (fn l => freeIdentifierEqRaw (tbl, #phasing (#cfg ctx), phase, l, e)) lits
                then NONE
                else SOME e

          val allowWildOverride = (#std (#cfg ctx) = D.R7rsSmall)
          val inputParam = freshStamp ctx

          fun compileRule [] =
                C.App (expandSlotRef "$stx-fail",
                       [C.Lit (C.CStr "no matching syntax-rules clause"), C.Var inputParam],
                       rcsp)
            | compileRule (r :: rest) =
                let
                  val (patS, tmplS) =
                    case Stx.syntaxList r of
                      SOME [p, t] => (p, t)
                    | _ => fail (Stx.syntaxSourceSpan r, "syntax-rules: rule must be (pattern template)")
                  val patTail =
                    case Stx.syntaxPair patS of
                      SOME (carP, cdrP) =>
                        if Stx.isIdentifier carP then
                          Stx.makePair (Stx.makeIdent ("_", Sc.empty, Stx.syntaxSourceSpan carP),
                                        cdrP, Stx.syntaxSourceSpan patS)
                        else fail (Stx.syntaxSourceSpan carP, "syntax-rules: pattern keyword must be an identifier")
                    | NONE => fail (Stx.syntaxSourceSpan patS, "syntax-rules: pattern must be a pair")

                  (* Ensure keyword `_` is treated as wildcard even if `_` is in lits *)
                  val cdrPatStx =
                    case Stx.syntaxPair patTail of
                      SOME (_, cdrP) => cdrP
                    | NONE => patTail
                  val (pnode, pvars) =
                    parsePattern (ctx, tbl, phase, effectiveEllip, lits, allowWildOverride, cdrPatStx)
                  val fullPat = PPair (PWild, pnode)
                  val matcher = compilePatternMatcher (ctx, Stx.syntaxSourceSpan patS, fullPat, pvars)
                  val resVar = freshStamp ctx
                  val scPat = freshScope ctx
                  val tmplWithSc = Stx.addScope (tmplS, scPat)
                  val tbl' =
                    List.foldl (fn ({stx = pvStx, name, depth, stamp, ...}, t) =>
                      let
                        val pvSc = Sc.add (Option.getOpt (Stx.identScopes pvStx, Sc.empty), scPat)
                      in
                        tableInsert (t, name, phase, pvSc,
                          {id = freshBindId ctx, kind = BindPatVar {stamp = stamp, depth = depth, name = name}, imported = false})
                      end)
                      tbl pvars
                  val tmplExp =
                    expandTemplateWithTable (tbl', effectiveEllip, tmplWithSc, 0, 0)

                  fun bindMatched ([], _, body) = body
                    | bindMatched (pv :: pvs, curList, body) =
                        C.Let ([(#stamp pv, C.PrimOp ("car", [curList], rcsp))],
                          bindMatched (pvs, C.PrimOp ("cdr", [curList], rcsp), body))
                  val listCursor = freshStamp ctx
                  val matchedBody =
                    if null pvars then tmplExp
                    else
                      C.Let ([(listCursor, C.Var resVar)],
                        bindMatched (pvars, C.Var listCursor, tmplExp))
                in
                  C.Let ([(resVar, C.App (matcher, [C.Var inputParam], rcsp))],
                    C.If (C.Var resVar, matchedBody, compileRule rest))
                end
        in
          C.Lam {
            id = freshLamId ctx,
            name = SOME "syntax-rules",
            span = rcsp,
            clauses = [(C.Fixed 1, [inputParam], compileRule rules)]
          }
        end

      and expandTemplateWithTable (tblCustom : table, ellipOpt : Stx.stx option, tmpl : Stx.stx, qqDepth : int, eDepth : int) : C.core_exp =
        expandTmplCore (ctx, tblCustom, phase, ellipOpt, tmpl, qqDepth, eDepth)

      and expandIdentifierSyntax (idSynStx : Stx.stx) : C.core_exp =
        let
          val isp = Stx.syntaxSourceSpan idSynStx
          val icsp = toCoreSpan isp
          val args =
            case Stx.syntaxList idSynStx of
              SOME (_ :: xs) => xs
            | _ => fail (isp, "identifier-syntax: malformed syntax")
          val inputParam = freshStamp ctx
        in
          case args of
            [tmplS] =>
              let
                val setKw = Stx.makeIdent ("set!", Sc.empty, isp)
                val p1 = C.App (expandSlotRef "$stx-pair?", [C.Var inputParam], icsp)
                val car1 = C.App (expandSlotRef "$stx-car", [C.Var inputParam], icsp)
                val cdr1 = C.App (expandSlotRef "$stx-cdr", [C.Var inputParam], icsp)
                val isSetForm =
                  C.If (p1,
                        C.App (expandSlotRef "$stx-free-id=?", [car1, emitStxConst (isp, setKw)], icsp),
                        C.Lit (C.CBool false))
                val tmplVar = freshStamp ctx
                val bareOrCallBranch =
                  C.Let ([(tmplVar, expandTemplateWithTable (tbl, NONE, tmplS, 0, 0))],
                    C.If (p1,
                          C.App (expandSlotRef "$stx-mk-pair",
                                 [C.Var tmplVar, cdr1,
                                  C.Lit (C.CStr (#file (#start isp))),
                                  C.Lit (C.CInt (IntInf.fromInt (#line (#start isp)))),
                                  C.Lit (C.CInt (IntInf.fromInt (#col (#start isp))))],
                                 icsp),
                          C.Var tmplVar))
                val setRejectBranch =
                  C.App (expandSlotRef "$stx-fail",
                         [C.Lit (C.CStr "identifier-syntax: cannot set! immutable identifier"),
                          C.Var inputParam],
                         icsp)
                val fnLam = C.Lam {
                  id = freshLamId ctx,
                  name = SOME "identifier-syntax",
                  span = icsp,
                  clauses = [(C.Fixed 1, [inputParam], C.If (isSetForm, setRejectBranch, bareOrCallBranch))]
                }
              in
                C.App (expandSlotRef "make-variable-transformer", [fnLam], icsp)
              end
          | [cl1, cl2] =>
              let
                val (id1, tmpl1) =
                  case Stx.syntaxList cl1 of
                    SOME [i, t] =>
                      if Stx.isIdentifier i then (i, t)
                      else fail (Stx.syntaxSourceSpan i, "identifier-syntax: expected identifier")
                  | _ => fail (Stx.syntaxSourceSpan cl1, "identifier-syntax: malformed first clause")
                val (setKw, id2, rhsVarId, tmpl2) =
                  case Stx.syntaxList cl2 of
                    SOME [lhs, t2] =>
                      (case Stx.syntaxList lhs of
                         SOME [sk, i2, eVar] =>
                           if Stx.isIdentifier sk andalso isCoreKw (ctx, tbl, phase, sk, "set!")
                              andalso Stx.isIdentifier i2 andalso Stx.isIdentifier eVar then
                             (sk, i2, eVar, t2)
                           else fail (Stx.syntaxSourceSpan lhs, "identifier-syntax: second clause must be ((set! id expr) tmpl)")
                       | _ => fail (Stx.syntaxSourceSpan lhs, "identifier-syntax: malformed set! pattern"))
                  | _ => fail (Stx.syntaxSourceSpan cl2, "identifier-syntax: malformed second clause")

                val sc1 = freshScope ctx
                val id1Stamp = freshStamp ctx
                val id1Sc = Sc.add (Option.getOpt (Stx.identScopes id1, Sc.empty), sc1)
                val tbl1 =
                  tableInsert (tbl, Option.valOf (Stx.identName id1), phase,
                    id1Sc,
                    {id = freshBindId ctx, kind = BindPatVar {stamp = id1Stamp, depth = 0, name = Option.valOf (Stx.identName id1)}, imported = false})
                val tmpl1Core = expandTemplateWithTable (tbl1, NONE, Stx.addScope (tmpl1, sc1), 0, 0)

                val sc2 = freshScope ctx
                val id2Stamp = freshStamp ctx
                val rhsStamp = freshStamp ctx
                val id2Sc = Sc.add (Option.getOpt (Stx.identScopes id2, Sc.empty), sc2)
                val rhsSc = Sc.add (Option.getOpt (Stx.identScopes rhsVarId, Sc.empty), sc2)
                val tbl2 =
                  tableInsert (
                    tableInsert (tbl, Option.valOf (Stx.identName id2), phase,
                      id2Sc,
                      {id = freshBindId ctx, kind = BindPatVar {stamp = id2Stamp, depth = 0, name = Option.valOf (Stx.identName id2)}, imported = false}),
                    Option.valOf (Stx.identName rhsVarId), phase,
                    rhsSc,
                    {id = freshBindId ctx, kind = BindPatVar {stamp = rhsStamp, depth = 0, name = Option.valOf (Stx.identName rhsVarId)}, imported = false})
                val tmpl2Core = expandTemplateWithTable (tbl2, NONE, Stx.addScope (tmpl2, sc2), 0, 0)

                val p1 = C.App (expandSlotRef "$stx-pair?", [C.Var inputParam], icsp)
                val car1 = C.App (expandSlotRef "$stx-car", [C.Var inputParam], icsp)
                val cdr1 = C.App (expandSlotRef "$stx-cdr", [C.Var inputParam], icsp)
                val isSetForm =
                  C.If (p1,
                        C.App (expandSlotRef "$stx-free-id=?", [car1, emitStxConst (isp, setKw)], icsp),
                        C.Lit (C.CBool false))

                val setBranch =
                  C.Let ([
                    (id2Stamp, C.App (expandSlotRef "$stx-car", [cdr1], icsp)),
                    (rhsStamp, C.App (expandSlotRef "$stx-car",
                                      [C.App (expandSlotRef "$stx-cdr", [cdr1], icsp)], icsp))
                  ], tmpl2Core)

                val bareOrCallBranch =
                  C.If (p1,
                        C.Let ([(id1Stamp, car1)],
                          C.App (expandSlotRef "$stx-mk-pair",
                                 [tmpl1Core, cdr1,
                                  C.Lit (C.CStr (#file (#start isp))),
                                  C.Lit (C.CInt (IntInf.fromInt (#line (#start isp)))),
                                  C.Lit (C.CInt (IntInf.fromInt (#col (#start isp))))],
                                 icsp)),
                        C.Let ([(id1Stamp, C.Var inputParam)], tmpl1Core))

                val fnLam = C.Lam {
                  id = freshLamId ctx,
                  name = SOME "var-id-syntax",
                  span = icsp,
                  clauses = [(C.Fixed 1, [inputParam], C.If (isSetForm, setBranch, bareOrCallBranch))]
                }
              in
                C.App (expandSlotRef "make-variable-transformer", [fnLam], icsp)
              end
          | _ => fail (isp, "identifier-syntax: expected 1 or 2 clauses")
        end

      and expandSyntaxCase (scStx : Stx.stx) : C.core_exp =
        let
          val scsp = Stx.syntaxSourceSpan scStx
          val sccsp = toCoreSpan scsp
          val args =
            case Stx.syntaxList scStx of
              SOME (_ :: xs) => xs
            | _ => fail (scsp, "syntax-case: malformed syntax")
          val (exprS, litsS, clauses) =
            case args of
              e :: l :: cs => (e, l, cs)
            | _ => fail (scsp, "syntax-case: expected expression, literals, and clauses")

          val lits =
            case Stx.syntaxList litsS of
              SOME ls =>
                (List.app (fn l =>
                  if not (Stx.isIdentifier l) then
                    fail (Stx.syntaxSourceSpan l, "syntax-case: literal must be an identifier")
                  else if Stx.identName l = SOME "_" orelse Stx.identName l = SOME "..." then
                    fail (Stx.syntaxSourceSpan l, "syntax-case: '_' and '...' cannot be literals")
                  else ()) ls;
                 ls)
            | NONE => fail (Stx.syntaxSourceSpan litsS, "syntax-case: expected proper list of literals")

          val ellipProbe = Stx.makeIdent ("...", Sc.empty, scsp)
          val ellipOpt = SOME ellipProbe

          val valExp = expandExpr (ctx, tbl, phase, exprS)
          val valVar = freshStamp ctx

          fun compileClauses [] =
                C.App (expandSlotRef "$stx-fail",
                       [C.Lit (C.CStr "syntax-case: no matching clause"), C.Var valVar],
                       sccsp)
            | compileClauses (cl :: rest) =
                let
                  val (patS, fenderOpt, bodyS) =
                    case Stx.syntaxList cl of
                      SOME [p, b] => (p, NONE, b)
                    | SOME [p, f, b] => (p, SOME f, b)
                    | _ => fail (Stx.syntaxSourceSpan cl, "syntax-case: clause must be (pat body) or (pat fender body)")
                  val (pnode, pvars) = parsePattern (ctx, tbl, phase, ellipOpt, lits, false, patS)
                  val matcher = compilePatternMatcher (ctx, Stx.syntaxSourceSpan patS, pnode, pvars)
                  val resVar = freshStamp ctx
                  val scPat = freshScope ctx
                  val tbl' =
                    List.foldl (fn ({stx = pvStx, name, depth, stamp, ...}, t) =>
                      let
                        val pvSc = Sc.add (Option.getOpt (Stx.identScopes pvStx, Sc.empty), scPat)
                      in
                        tableInsert (t, name, phase, pvSc,
                          {id = freshBindId ctx, kind = BindPatVar {stamp = stamp, depth = depth, name = name}, imported = false})
                      end)
                      tbl pvars
                  val bodyExp = expandExpr (ctx, tbl', phase, Stx.addScope (bodyS, scPat))
                  val restExp = compileClauses rest
                  val innerBody =
                    case fenderOpt of
                      NONE => bodyExp
                    | SOME fS =>
                        let val fExp = expandExpr (ctx, tbl', phase, Stx.addScope (fS, scPat)) in
                          C.If (fExp, bodyExp, restExp)
                        end
                  val listCursor = freshStamp ctx
                  fun bindMatched ([], _, b) = b
                    | bindMatched (pv :: pvs, cur, b) =
                        C.Let ([(#stamp pv, C.PrimOp ("car", [cur], sccsp))],
                          bindMatched (pvs, C.PrimOp ("cdr", [cur], sccsp), b))
                  val matchedExpr =
                    if null pvars then innerBody
                    else C.Let ([(listCursor, C.Var resVar)], bindMatched (pvars, C.Var listCursor, innerBody))
                in
                  C.Let ([(resVar, C.App (matcher, [C.Var valVar], sccsp))],
                    C.If (C.Var resVar, matchedExpr, restExp))
                end
        in
          C.Let ([(valVar, valExp)], compileClauses clauses)
        end

      and expandWithSyntax (wsStx : Stx.stx) : C.core_exp =
        let
          val wsp = Stx.syntaxSourceSpan wsStx
          val wcsp = toCoreSpan wsp
          val (bsStx, bodyStxs) =
            case Stx.syntaxList wsStx of
              SOME (_ :: bs :: body) =>
                if null body then fail (wsp, "with-syntax: expected body expression")
                else (bs, body)
            | _ => fail (wsp, "with-syntax: malformed syntax")
          val pairs =
            case Stx.syntaxList bsStx of
              SOME ps =>
                List.map (fn p =>
                  case Stx.syntaxList p of
                    SOME [pat, rhs] => (pat, rhs)
                  | _ => fail (Stx.syntaxSourceSpan p, "with-syntax: binding must be (pattern expr)")) ps
            | NONE => fail (Stx.syntaxSourceSpan bsStx, "with-syntax: expected binding list")
          val ellipOpt = SOME (Stx.makeIdent ("...", Sc.empty, wsp))
          val parsed =
            List.map (fn (pat, rhs) =>
              let
                val (pnode, pvars) = parsePattern (ctx, tbl, phase, ellipOpt, [], false, pat)
                val matcher = compilePatternMatcher (ctx, Stx.syntaxSourceSpan pat, pnode, pvars)
                val rhsVar = freshStamp ctx
                val resVar = freshStamp ctx
                val rhsExp = expandExpr (ctx, tbl, phase, rhs)
              in
                (pvars, matcher, rhsVar, resVar, rhsExp)
              end) pairs
          val allPvars = List.concat (List.map #1 parsed)
          val () =
            let
              fun checkDup [] = ()
                | checkDup (pv :: rest) =
                    if List.exists (fn pv2 => Stx.boundIdentifierEq (#stx pv, #stx pv2)) rest then
                      fail (Stx.syntaxSourceSpan (#stx pv), "with-syntax: duplicate pattern variable " ^ #name pv)
                    else checkDup rest
            in
              checkDup allPvars
            end
          val scPat = freshScope ctx
          val tbl' =
            List.foldl (fn ({stx = pvStx, name, depth, stamp, ...}, t) =>
              let
                val pvSc = Sc.add (Option.getOpt (Stx.identScopes pvStx, Sc.empty), scPat)
              in
                tableInsert (t, name, phase, pvSc,
                  {id = freshBindId ctx, kind = BindPatVar {stamp = stamp, depth = depth, name = name}, imported = false})
              end)
              tbl allPvars
          val bodyExp = expandBody (ctx, tbl', phase, List.map (fn b => Stx.addScope (b, scPat)) bodyStxs, wsp)
          fun wrapMatches ([], inner) = inner
            | wrapMatches ((pvars, matcher, rhsVar, resVar, _) :: rest, inner) =
                let
                  val listCursor = freshStamp ctx
                  fun bindMatched ([], _, b) = b
                    | bindMatched (pv :: pvs, cur, b) =
                        C.Let ([(#stamp pv, C.PrimOp ("car", [cur], wcsp))],
                          bindMatched (pvs, C.PrimOp ("cdr", [cur], wcsp), b))
                  val okBody = wrapMatches (rest, inner)
                  val matchedBody =
                    if null pvars then okBody
                    else C.Let ([(listCursor, C.Var resVar)], bindMatched (pvars, C.Var listCursor, okBody))
                in
                  C.Let ([(resVar, C.App (matcher, [C.Var rhsVar], wcsp))],
                    C.If (C.Var resVar,
                          matchedBody,
                          C.App (expandSlotRef "$stx-fail",
                                 [C.Lit (C.CStr "with-syntax: pattern match failed"), C.Var rhsVar],
                                 wcsp)))
                end
          val rhsBindings = List.map (fn (_, _, rhsVar, _, rhsExp) => (rhsVar, rhsExp)) parsed
        in
          if null rhsBindings then bodyExp
          else C.Let (rhsBindings, wrapMatches (parsed, bodyExp))
        end

      (* ---- Expand derived expression forms ---- *)

      and expandCond (clauses : Stx.stx list) : C.core_exp =
        case clauses of
          [] => C.Lit C.CVoid
        | cl :: rest =>
            let val clSp = Stx.syntaxSourceSpan cl in
              case Stx.syntaxList cl of
                SOME (test :: body) =>
                  if Stx.isIdentifier test andalso isCoreKw (ctx, tbl, phase, test, "else") then
                    if not (null rest) then fail (clSp, "cond: else clause must be last")
                    else if null body then fail (clSp, "cond: else clause requires expression")
                    else expandSeq (body, clSp)
                  else
                    (case body of
                       [] =>
                         let val tv = freshStamp ctx in
                           C.Let ([(tv, expandExpr (ctx, tbl, phase, test))],
                             C.If (C.Var tv, C.Var tv, expandCond rest))
                         end
                     | [arrow, proc] =>
                         if Stx.isIdentifier arrow andalso isCoreKw (ctx, tbl, phase, arrow, "=>") then
                           let val tv = freshStamp ctx in
                             C.Let ([(tv, expandExpr (ctx, tbl, phase, test))],
                               C.If (C.Var tv,
                                     C.App (expandExpr (ctx, tbl, phase, proc), [C.Var tv], toCoreSpan clSp),
                                     expandCond rest))
                           end
                         else
                           C.If (expandExpr (ctx, tbl, phase, test),
                                 expandSeq (body, clSp),
                                 expandCond rest)
                     | _ =>
                         C.If (expandExpr (ctx, tbl, phase, test),
                               expandSeq (body, clSp),
                               expandCond rest))
              | _ => fail (clSp, "cond: malformed clause")
            end

      and expandCase (keyS : Stx.stx, clauses : Stx.stx list) : C.core_exp =
        let
          val keyVar = freshStamp ctx
          val keyExp = expandExpr (ctx, tbl, phase, keyS)
          fun build [] = C.Lit C.CVoid
            | build (cl :: rest) =
                let val clSp = Stx.syntaxSourceSpan cl in
                  case Stx.syntaxList cl of
                    SOME (datums :: body) =>
                      if Stx.isIdentifier datums andalso isCoreKw (ctx, tbl, phase, datums, "else") then
                        if not (null rest) then fail (clSp, "case: else clause must be last")
                        else if null body then fail (clSp, "case: else clause requires expression")
                        else
                          (case body of
                             [arrow, proc] =>
                               if Stx.isIdentifier arrow andalso isCoreKw (ctx, tbl, phase, arrow, "=>")
                                  andalso #std (#cfg ctx) = D.R7rsSmall then
                                 C.App (expandExpr (ctx, tbl, phase, proc), [C.Var keyVar], toCoreSpan clSp)
                               else expandSeq (body, clSp)
                           | _ => expandSeq (body, clSp))
                      else
                        (case Stx.syntaxList datums of
                           SOME ds =>
                             let
                               fun mkCond [] = C.Lit (C.CBool false)
                                 | mkCond [d] =
                                     C.PrimOp ("eqv?", [C.Var keyVar, C.Lit (datumToConst (clSp, Stx.syntaxToDatum d))], toCoreSpan clSp)
                                 | mkCond (d :: dr) =
                                     C.If (C.PrimOp ("eqv?", [C.Var keyVar, C.Lit (datumToConst (clSp, Stx.syntaxToDatum d))], toCoreSpan clSp),
                                           C.Lit (C.CBool true),
                                           mkCond dr)
                               val thenExp =
                                 case body of
                                   [arrow, proc] =>
                                     if Stx.isIdentifier arrow andalso isCoreKw (ctx, tbl, phase, arrow, "=>")
                                        andalso #std (#cfg ctx) = D.R7rsSmall then
                                       C.App (expandExpr (ctx, tbl, phase, proc), [C.Var keyVar], toCoreSpan clSp)
                                     else expandSeq (body, clSp)
                                 | _ => if null body then fail (clSp, "case: clause requires expression")
                                        else expandSeq (body, clSp)
                             in
                               C.If (mkCond ds, thenExp, build rest)
                             end
                         | NONE => fail (Stx.syntaxSourceSpan datums, "case: expected datum list"))
                  | _ => fail (clSp, "case: malformed clause")
                end
        in
          C.Let ([(keyVar, keyExp)], build clauses)
        end

      and expandAnd [] = C.Lit (C.CBool true)
        | expandAnd [e] = expandExpr (ctx, tbl, phase, e)
        | expandAnd (e :: rest) =
            C.If (expandExpr (ctx, tbl, phase, e), expandAnd rest, C.Lit (C.CBool false))

      and expandOr [] = C.Lit (C.CBool false)
        | expandOr [e] = expandExpr (ctx, tbl, phase, e)
        | expandOr (e :: rest) =
            let val tv = freshStamp ctx in
              C.Let ([(tv, expandExpr (ctx, tbl, phase, e))],
                C.If (C.Var tv, C.Var tv, expandOr rest))
            end

      and expandQuasiquote (tmpl : Stx.stx, depth : int) : C.core_exp =
        let
          val qsp = Stx.syntaxSourceSpan tmpl
          val qcsp = toCoreSpan qsp
          fun lit d = C.Lit (datumToConst (qsp, d))
          fun isSplice el =
            case Stx.syntaxPair el of
              SOME (carS, cdrS) =>
                if depth = 1 andalso isCoreKw (ctx, tbl, phase, carS, "unquote-splicing") then
                  (case Stx.syntaxList cdrS of
                     SOME [e] => SOME e
                   | _ => fail (Stx.syntaxSourceSpan el, "unquote-splicing expects 1 argument"))
                else NONE
            | NONE => NONE
        in
          case Stx.syntaxPair tmpl of
            SOME (carS, cdrS) =>
              if isCoreKw (ctx, tbl, phase, carS, "unquote") then
                (case Stx.syntaxList cdrS of
                   SOME [e] =>
                     if depth = 1 then expandExpr (ctx, tbl, phase, e)
                     else
                       C.PrimOp ("list", [lit (Stx.syntaxToDatum carS), expandQuasiquote (e, depth - 1)], qcsp)
                 | _ => fail (qsp, "unquote expects 1 argument"))
              else if isCoreKw (ctx, tbl, phase, carS, "quasiquote") then
                (case Stx.syntaxList cdrS of
                   SOME [e] =>
                     C.PrimOp ("list", [lit (Stx.syntaxToDatum carS), expandQuasiquote (e, depth + 1)], qcsp)
                 | _ => fail (qsp, "quasiquote expects 1 argument"))
              else if isCoreKw (ctx, tbl, phase, carS, "unquote-splicing") then
                if depth = 1 then fail (qsp, "unquote-splicing outside list or vector")
                else
                  (case Stx.syntaxList cdrS of
                     SOME [e] =>
                       C.PrimOp ("list", [lit (Stx.syntaxToDatum carS), expandQuasiquote (e, depth - 1)], qcsp)
                   | _ => fail (qsp, "unquote-splicing expects 1 argument"))
              else
                (case isSplice carS of
                   SOME splE =>
                     C.PrimOp ("append", [expandExpr (ctx, tbl, phase, splE), expandQuasiquote (cdrS, depth)], qcsp)
                 | NONE =>
                     C.PrimOp ("cons", [expandQuasiquote (carS, depth), expandQuasiquote (cdrS, depth)], qcsp))
          | NONE =>
              case Stx.syntaxVector tmpl of
                SOME v =>
                  let
                    val elems = Vector.foldr op:: [] v
                    fun walkVec [] = C.Lit C.CNull
                      | walkVec (el :: rest) =
                          case isSplice el of
                            SOME splE => C.PrimOp ("append", [expandExpr (ctx, tbl, phase, splE), walkVec rest], qcsp)
                          | NONE => C.PrimOp ("cons", [expandQuasiquote (el, depth), walkVec rest], qcsp)
                    val listExp = walkVec elems
                    val lenFn = freshStamp ctx
                    val vecVar = freshStamp ctx
                    val lstVar = freshStamp ctx
                    val idxVar = freshStamp ctx
                    val loopVar = freshStamp ctx
                  in
                    (* Convert listExp to vector in pure ScmCore *)
                    C.Let ([(lstVar, listExp)],
                      C.Let ([(vecVar, C.PrimOp ("make-vector", [C.PrimOp ("length", [C.Var lstVar], qcsp)], qcsp))],
                        C.LetrecStar ([(loopVar, C.Lam {
                          id = freshLamId ctx,
                          name = SOME "qq-vec",
                          span = qcsp,
                          clauses = [(C.Fixed 2, [idxVar, lenFn],
                            C.If (C.PrimOp ("null?", [C.Var lenFn], qcsp),
                                  C.Var vecVar,
                                  C.Begin [
                                    C.PrimOp ("vector-set!", [C.Var vecVar, C.Var idxVar, C.PrimOp ("car", [C.Var lenFn], qcsp)], qcsp),
                                    C.App (C.Var loopVar, [
                                      C.PrimOp ("+", [C.Var idxVar, C.Lit (C.CInt 1)], qcsp),
                                      C.PrimOp ("cdr", [C.Var lenFn], qcsp)
                                    ], qcsp)
                                  ]))]
                        })], C.App (C.Var loopVar, [C.Lit (C.CInt 0), C.Var lstVar], qcsp))))
                  end
              | NONE => lit (Stx.syntaxToDatum tmpl)
        end

      and expandSeq ([] : Stx.stx list, seqSp : S.span) : C.core_exp =
            fail (seqSp, "empty expression sequence")
        | expandSeq ([e], _) = expandExpr (ctx, tbl, phase, e)
        | expandSeq (es, _) =
            C.Begin (List.map (fn e => expandExpr (ctx, tbl, phase, e)) es)

      and expandDo (args : Stx.stx list, doSp : S.span) : C.core_exp =
        let
          val (varSpecsS, testClauseS, cmds) =
            case args of
              vs :: tc :: cs => (vs, tc, cs)
            | _ => fail (doSp, "do: malformed syntax")
          val varSpecs =
            case Stx.syntaxList varSpecsS of
              SOME vs =>
                List.map (fn v =>
                  case Stx.syntaxList v of
                    SOME [id, init] =>
                      if Stx.isIdentifier id then (id, init, id)
                      else fail (Stx.syntaxSourceSpan id, "do: expected variable identifier")
                  | SOME [id, init, step] =>
                      if Stx.isIdentifier id then (id, init, step)
                      else fail (Stx.syntaxSourceSpan id, "do: expected variable identifier")
                  | _ => fail (Stx.syntaxSourceSpan v, "do: invalid variable spec")) vs
            | NONE => fail (Stx.syntaxSourceSpan varSpecsS, "do: expected variable list")
          val (testS, resExprs) =
            case Stx.syntaxList testClauseS of
              SOME (t :: rs) => (t, rs)
            | _ => fail (Stx.syntaxSourceSpan testClauseS, "do: expected (test expr ...) clause")
          val scDo = freshScope ctx
          val loopStamp = freshStamp ctx
          val varStamps = List.map (fn (id, _, _) => (Stx.addScope (id, scDo), freshStamp ctx)) varSpecs
          val () =
            let
              fun checkDup [] = ()
                | checkDup ((id, _) :: rest) =
                    if List.exists (fn (id2, _) => Stx.boundIdentifierEq (id, id2)) rest then
                      fail (Stx.syntaxSourceSpan id, "do: duplicate loop variable")
                    else checkDup rest
            in
              checkDup varStamps
            end
          val tbl' =
            List.foldl (fn ((id, st), t) =>
              let val nm = Option.valOf (Stx.identName id) in
                tableInsert (t, nm, phase, Option.valOf (Stx.identScopes id),
                  {id = freshBindId ctx, kind = BindLex (st, nm), imported = false})
              end) tbl varStamps
          val initExps = List.map (fn (_, init, _) => expandExpr (ctx, tbl, phase, init)) varSpecs
          val testExp = expandExpr (ctx, tbl', phase, Stx.addScope (testS, scDo))
          val resExp =
            if null resExprs then C.Lit C.CVoid
            else expandSeqBody (tbl', List.map (fn r => Stx.addScope (r, scDo)) resExprs, doSp)
          val cmdExps = List.map (fn c => expandExpr (ctx, tbl', phase, Stx.addScope (c, scDo))) cmds
          val stepExps = List.map (fn (_, _, step) => expandExpr (ctx, tbl', phase, Stx.addScope (step, scDo))) varSpecs
          val iterCall = C.App (C.Var loopStamp, stepExps, toCoreSpan doSp)
          val loopBody =
            C.If (testExp,
                  resExp,
                  if null cmdExps then iterCall else C.Begin (cmdExps @ [iterCall]))
          val loopLam = C.Lam {
            id = freshLamId ctx,
            name = SOME "do-loop",
            span = toCoreSpan doSp,
            clauses = [(C.Fixed (List.length varStamps), List.map #2 varStamps, loopBody)]
          }
        in
          C.LetrecStar ([(loopStamp, loopLam)],
            C.App (C.Var loopStamp, initExps, toCoreSpan doSp))
        end

      and expandSeqBody (tblB : table, es : Stx.stx list, bSp : S.span) : C.core_exp =
        case es of
          [] => fail (bSp, "empty sequence")
        | [e] => expandExpr (ctx, tblB, phase, e)
        | _ => C.Begin (List.map (fn e => expandExpr (ctx, tblB, phase, e)) es)

      and expandFormals (formalsS : Stx.stx, scLam : Sc.scope) : C.arity * (Stx.stx * int) list =
        let
          val (req, tail) = Stx.syntaxImproperList formalsS
          val hasRest = not (Stx.isNull tail)
          val allIds =
            if hasRest then
              if Stx.isIdentifier tail then req @ [tail]
              else fail (Stx.syntaxSourceSpan tail, "lambda: invalid rest parameter")
            else req
          val checked =
            List.map (fn p =>
              if Stx.isIdentifier p then p
              else fail (Stx.syntaxSourceSpan p, "lambda: formal parameter must be an identifier")) allIds
          fun checkDup [] = ()
            | checkDup (p :: rest) =
                if List.exists (fn q => Stx.boundIdentifierEq (p, q)) rest then
                  fail (Stx.syntaxSourceSpan p, "lambda: duplicate formal parameter " ^ Option.valOf (Stx.identName p))
                else checkDup rest
          val () = checkDup checked
          val ar = if hasRest then C.AtLeast (List.length req) else C.Fixed (List.length req)
          val pairs = List.map (fn p => (Stx.addScope (p, scLam), freshStamp ctx)) checked
        in
          (ar, pairs)
        end

      and expandLambdaClause (formalsS : Stx.stx, bodyStxs : Stx.stx list, clSp : S.span) : C.arity * int list * C.core_exp =
        let
          val scLam = freshScope ctx
          val (ar, paramPairs) = expandFormals (formalsS, scLam)
          val tbl' =
            List.foldl (fn ((id, st), t) =>
              let
                val nm = Option.valOf (Stx.identName id)
                val scs = Option.valOf (Stx.identScopes id)
              in
                tableInsert (t, nm, phase, scs,
                  {id = freshBindId ctx, kind = BindLex (st, nm), imported = false})
              end) tbl paramPairs
          val bodyWithSc = List.map (fn b => Stx.addScope (b, scLam)) bodyStxs
          val bodyCore = expandBody (ctx, tbl', phase, bodyWithSc, clSp)
        in
          (ar, List.map #2 paramPairs, bodyCore)
        end

      and expandLetForm (args : Stx.stx list, lSp : S.span) : C.core_exp =
        case args of
          nameOrBinds :: rest =>
            if Stx.isIdentifier nameOrBinds then
              (* Named let *)
              (case rest of
                 bindsS :: bodyStxs =>
                   if null bodyStxs then fail (lSp, "let: expected body")
                   else
                     let
                       val pairs =
                         case Stx.syntaxList bindsS of
                           SOME ps =>
                             List.map (fn p =>
                               case Stx.syntaxList p of
                                 SOME [id, rhs] =>
                                   if Stx.isIdentifier id then (id, rhs)
                                   else fail (Stx.syntaxSourceSpan id, "let: expected variable identifier")
                               | _ => fail (Stx.syntaxSourceSpan p, "let: invalid binding")) ps
                         | NONE => fail (Stx.syntaxSourceSpan bindsS, "let: expected binding list")
                       val scLet = freshScope ctx
                       val nameId = Stx.addScope (nameOrBinds, scLet)
                       val nameStamp = freshStamp ctx
                       val paramPairs = List.map (fn (id, _) => (Stx.addScope (id, scLet), freshStamp ctx)) pairs
                       fun checkDup [] = ()
                         | checkDup ((p, _) :: ps) =
                             if List.exists (fn (q, _) => Stx.boundIdentifierEq (p, q)) ps then
                               fail (Stx.syntaxSourceSpan p, "let: duplicate binding " ^ Option.valOf (Stx.identName p))
                             else checkDup ps
                       val () = checkDup paramPairs
                       val initExps = List.map (fn (_, rhs) => expandExpr (ctx, tbl, phase, rhs)) pairs
                       val tblWithName =
                         tableInsert (tbl, Option.valOf (Stx.identName nameId), phase,
                           Option.valOf (Stx.identScopes nameId),
                           {id = freshBindId ctx, kind = BindLex (nameStamp, Option.valOf (Stx.identName nameId)), imported = false})
                       val tblBody =
                         List.foldl (fn ((id, st), t) =>
                           let val nm = Option.valOf (Stx.identName id) in
                             tableInsert (t, nm, phase, Option.valOf (Stx.identScopes id),
                               {id = freshBindId ctx, kind = BindLex (st, nm), imported = false})
                           end) tblWithName paramPairs
                       val bodyCore = expandBody (ctx, tblBody, phase,
                         List.map (fn b => Stx.addScope (b, scLet)) bodyStxs, lSp)
                       val lamExp = C.Lam {
                         id = freshLamId ctx,
                         name = Stx.identName nameId,
                         span = toCoreSpan lSp,
                         clauses = [(C.Fixed (List.length paramPairs), List.map #2 paramPairs, bodyCore)]
                       }
                     in
                       C.LetrecStar ([(nameStamp, lamExp)],
                         C.App (C.Var nameStamp, initExps, toCoreSpan lSp))
                     end
               | [] => fail (lSp, "let: malformed named let"))
            else
              (case rest of
                 [] => fail (lSp, "let: expected body")
               | bodyStxs =>
                   let
                     val pairs =
                       case Stx.syntaxList nameOrBinds of
                         SOME ps =>
                           List.map (fn p =>
                             case Stx.syntaxList p of
                               SOME [id, rhs] =>
                                 if Stx.isIdentifier id then (id, rhs)
                                 else fail (Stx.syntaxSourceSpan id, "let: expected variable identifier")
                             | _ => fail (Stx.syntaxSourceSpan p, "let: invalid binding")) ps
                       | NONE => fail (Stx.syntaxSourceSpan nameOrBinds, "let: expected binding list")
                     val scLet = freshScope ctx
                     val paramPairs = List.map (fn (id, _) => (Stx.addScope (id, scLet), freshStamp ctx)) pairs
                     fun checkDup [] = ()
                       | checkDup ((p, _) :: ps) =
                           if List.exists (fn (q, _) => Stx.boundIdentifierEq (p, q)) ps then
                             fail (Stx.syntaxSourceSpan p, "let: duplicate binding " ^ Option.valOf (Stx.identName p))
                           else checkDup ps
                     val () = checkDup paramPairs
                     val initExps = List.map (fn (_, rhs) => expandExpr (ctx, tbl, phase, rhs)) pairs
                     val tblBody =
                       List.foldl (fn ((id, st), t) =>
                         let val nm = Option.valOf (Stx.identName id) in
                           tableInsert (t, nm, phase, Option.valOf (Stx.identScopes id),
                             {id = freshBindId ctx, kind = BindLex (st, nm), imported = false})
                         end) tbl paramPairs
                     val bodyCore = expandBody (ctx, tblBody, phase,
                       List.map (fn b => Stx.addScope (b, scLet)) bodyStxs, lSp)
                     val letBinds = ListPair.zip (List.map #2 paramPairs, initExps)
                   in
                     if null letBinds then bodyCore else C.Let (letBinds, bodyCore)
                   end)
        | [] => fail (lSp, "let: malformed syntax")

      and expandLetStarForm (args : Stx.stx list, lSp : S.span) : C.core_exp =
        case args of
          bindsS :: bodyStxs =>
            if null bodyStxs then fail (lSp, "let*: expected body")
            else
              let
                val pairs =
                  case Stx.syntaxList bindsS of
                    SOME ps =>
                      List.map (fn p =>
                        case Stx.syntaxList p of
                          SOME [id, rhs] =>
                            if Stx.isIdentifier id then (id, rhs)
                            else fail (Stx.syntaxSourceSpan id, "let*: expected variable identifier")
                        | _ => fail (Stx.syntaxSourceSpan p, "let*: invalid binding")) ps
                  | NONE => fail (Stx.syntaxSourceSpan bindsS, "let*: expected binding list")
                fun nest ([], curTbl, addedScopes) =
                      let
                        val bodySc = List.foldl (fn (sc, bs) => List.map (fn b => Stx.addScope (b, sc)) bs) bodyStxs addedScopes
                      in
                        expandBody (ctx, curTbl, phase, bodySc, lSp)
                      end
                  | nest ((id, rhs) :: rest, curTbl, addedScopes) =
                      let
                        val rhsSc = List.foldl (fn (sc, s) => Stx.addScope (s, sc)) rhs addedScopes
                        val rhsExp = expandExpr (ctx, curTbl, phase, rhsSc)
                        val scStep = freshScope ctx
                        val idSc = Stx.addScopes (id, Sc.add (Sc.fromList addedScopes, scStep))
                        val st = freshStamp ctx
                        val nm = Option.valOf (Stx.identName idSc)
                        val nextTbl =
                          tableInsert (curTbl, nm, phase, Option.valOf (Stx.identScopes idSc),
                            {id = freshBindId ctx, kind = BindLex (st, nm), imported = false})
                      in
                        C.Let ([(st, rhsExp)], nest (rest, nextTbl, addedScopes @ [scStep]))
                      end
              in
                nest (pairs, tbl, [])
              end
        | [] => fail (lSp, "let*: malformed syntax")

      and expandLetrecForm (isStar : bool, args : Stx.stx list, lSp : S.span) : C.core_exp =
        case args of
          bindsS :: bodyStxs =>
            if null bodyStxs then fail (lSp, "letrec: expected body")
            else
              let
                val _ = isStar
                val pairs =
                  case Stx.syntaxList bindsS of
                    SOME ps =>
                      List.map (fn p =>
                        case Stx.syntaxList p of
                          SOME [id, rhs] =>
                            if Stx.isIdentifier id then (id, rhs)
                            else fail (Stx.syntaxSourceSpan id, "letrec: expected variable identifier")
                        | _ => fail (Stx.syntaxSourceSpan p, "letrec: invalid binding")) ps
                  | NONE => fail (Stx.syntaxSourceSpan bindsS, "letrec: expected binding list")
                val scRec = freshScope ctx
                val paramPairs = List.map (fn (id, rhs) => (Stx.addScope (id, scRec), Stx.addScope (rhs, scRec), freshStamp ctx)) pairs
                fun checkDup [] = ()
                  | checkDup ((p, _, _) :: ps) =
                      if List.exists (fn (q, _, _) => Stx.boundIdentifierEq (p, q)) ps then
                        fail (Stx.syntaxSourceSpan p, "letrec: duplicate binding " ^ Option.valOf (Stx.identName p))
                      else checkDup ps
                val () = checkDup paramPairs
                val tbl' =
                  List.foldl (fn ((id, _, st), t) =>
                    let val nm = Option.valOf (Stx.identName id) in
                      tableInsert (t, nm, phase, Option.valOf (Stx.identScopes id),
                        {id = freshBindId ctx, kind = BindLex (st, nm), imported = false})
                    end) tbl paramPairs
                val recBinds = List.map (fn (_, rhs, st) => (st, expandExpr (ctx, tbl', phase, rhs))) paramPairs
                val bodyCore = expandBody (ctx, tbl', phase,
                  List.map (fn b => Stx.addScope (b, scRec)) bodyStxs, lSp)
              in
                if null recBinds then bodyCore else C.LetrecStar (recBinds, bodyCore)
              end
        | [] => fail (lSp, "letrec: malformed syntax")

      and expandLetValuesForm (isStar : bool, args : Stx.stx list, lSp : S.span) : C.core_exp =
        case args of
          bindsS :: bodyStxs =>
            if null bodyStxs then fail (lSp, "let-values: expected body")
            else
              let
                val pairs =
                  case Stx.syntaxList bindsS of
                    SOME ps =>
                      List.map (fn p =>
                        case Stx.syntaxList p of
                          SOME [formals, rhs] => (formals, rhs)
                        | _ => fail (Stx.syntaxSourceSpan p, "let-values: invalid binding")) ps
                  | NONE => fail (Stx.syntaxSourceSpan bindsS, "let-values: expected binding list")
              in
                if isStar then
                  let
                    fun nest ([], curTbl, addedScopes) =
                          let val bodySc = List.foldl (fn (sc, bs) => List.map (fn b => Stx.addScope (b, sc)) bs) bodyStxs addedScopes in
                            expandBody (ctx, curTbl, phase, bodySc, lSp)
                          end
                      | nest ((formals, rhs) :: rest, curTbl, addedScopes) =
                          let
                            val rhsSc = List.foldl (fn (sc, s) => Stx.addScope (s, sc)) rhs addedScopes
                            val rhsExp = expandExpr (ctx, curTbl, phase, rhsSc)
                            val scStep = freshScope ctx
                            val fSc = List.foldl (fn (sc, s) => Stx.addScope (s, sc)) (Stx.addScope (formals, scStep)) addedScopes
                            val (ar, paramPairs) = expandFormals (fSc, scStep)
                            val nextTbl =
                              List.foldl (fn ((id, st), t) =>
                                let val nm = Option.valOf (Stx.identName id) in
                                  tableInsert (t, nm, phase, Option.valOf (Stx.identScopes id),
                                    {id = freshBindId ctx, kind = BindLex (st, nm), imported = false})
                                end) curTbl paramPairs
                            val inner = nest (rest, nextTbl, addedScopes @ [scStep])
                          in
                            C.CallWithValues (
                              C.Lam {id = freshLamId ctx, name = NONE, span = toCoreSpan lSp, clauses = [(C.Fixed 0, [], rhsExp)]},
                              C.Lam {id = freshLamId ctx, name = NONE, span = toCoreSpan lSp, clauses = [(ar, List.map #2 paramPairs, inner)]},
                              toCoreSpan lSp)
                          end
                  in
                    nest (pairs, tbl, [])
                  end
                else
                  let
                    val scLv = freshScope ctx
                    val rhsExps = List.map (fn (_, rhs) => expandExpr (ctx, tbl, phase, rhs)) pairs
                    val parsedFormals = List.map (fn (f, _) => expandFormals (f, scLv)) pairs
                    val allParams = List.concat (List.map #2 parsedFormals)
                    fun checkDup [] = ()
                      | checkDup ((p, _) :: ps) =
                          if List.exists (fn (q, _) => Stx.boundIdentifierEq (p, q)) ps then
                            fail (Stx.syntaxSourceSpan p, "let-values: duplicate variable")
                          else checkDup ps
                    val () = checkDup allParams
                    val tbl' =
                      List.foldl (fn ((id, st), t) =>
                        let val nm = Option.valOf (Stx.identName id) in
                          tableInsert (t, nm, phase, Option.valOf (Stx.identScopes id),
                            {id = freshBindId ctx, kind = BindLex (st, nm), imported = false})
                        end) tbl allParams
                    val bodyCore = expandBody (ctx, tbl', phase, List.map (fn b => Stx.addScope (b, scLv)) bodyStxs, lSp)
                    fun chain ([], [], _) = bodyCore
                      | chain ((ar, ps) :: frest, rExp :: rrest, _) =
                          C.CallWithValues (
                            C.Lam {id = freshLamId ctx, name = NONE, span = toCoreSpan lSp, clauses = [(C.Fixed 0, [], rExp)]},
                            C.Lam {id = freshLamId ctx, name = NONE, span = toCoreSpan lSp,
                                   clauses = [(ar, List.map #2 ps, chain (frest, rrest, ()))]},
                            toCoreSpan lSp)
                      | chain _ = bodyCore
                  in
                    chain (parsedFormals, rhsExps, ())
                  end
              end
        | [] => fail (lSp, "let-values: malformed syntax")

      and expandGuard (args : Stx.stx list, gSp : S.span) : C.core_exp =
        case args of
          specS :: bodyStxs =>
            if null bodyStxs then fail (gSp, "guard: expected body")
            else
              (case Stx.syntaxList specS of
                 SOME (varS :: clauses) =>
                   if not (Stx.isIdentifier varS) then
                     fail (Stx.syntaxSourceSpan varS, "guard: expected condition variable")
                   else
                     let
                       val gcsp = toCoreSpan gSp
                       val scG = freshScope ctx
                       val varId = Stx.addScope (varS, scG)
                       val exnStamp = freshStamp ctx
                       val tblG =
                         tableInsert (tbl, Option.valOf (Stx.identName varId), phase,
                           Option.valOf (Stx.identScopes varId),
                           {id = freshBindId ctx, kind = BindLex (exnStamp, Option.valOf (Stx.identName varId)), imported = false})
                       val escapeK = freshStamp ctx
                       val innerK = freshStamp ctx
                       val thunkRes = freshStamp ctx
                       val bodyCore = expandBody (ctx, tbl, phase, bodyStxs, gSp)
                       val reraise =
                         C.App (C.Var innerK, [C.Lam {
                           id = freshLamId ctx,
                           name = NONE,
                           span = gcsp,
                           clauses = [(C.Fixed 0, [], C.RaiseContinuable (C.Var exnStamp, gcsp))]
                         }], gcsp)
                       fun compileGuardClauses [] = reraise
                         | compileGuardClauses cs =
                             let
                               fun hasElse [] = false
                                 | hasElse [c] =
                                     (case Stx.syntaxList c of
                                        SOME (t :: _) => Stx.isIdentifier t andalso isCoreKw (ctx, tblG, phase, t, "else")
                                      | _ => false)
                                 | hasElse (_ :: cr) = hasElse cr
                               fun build [] = reraise
                                 | build (cl :: rest) =
                                     let val clSp = Stx.syntaxSourceSpan cl in
                                       case Stx.syntaxList cl of
                                         SOME (t :: b) =>
                                           if Stx.isIdentifier t andalso isCoreKw (ctx, tblG, phase, t, "else") then
                                             expandSeqBody (tblG, List.map (fn x => Stx.addScope (x, scG)) b, clSp)
                                           else
                                             let
                                               val tExp = expandExpr (ctx, tblG, phase, Stx.addScope (t, scG))
                                             in
                                               case b of
                                                 [] =>
                                                   let val tv = freshStamp ctx in
                                                     C.Let ([(tv, tExp)],
                                                       C.If (C.Var tv, C.Var tv, build rest))
                                                   end
                                               | [arrow, proc] =>
                                                   if Stx.isIdentifier arrow andalso isCoreKw (ctx, tblG, phase, arrow, "=>") then
                                                     let val tv = freshStamp ctx in
                                                       C.Let ([(tv, tExp)],
                                                         C.If (C.Var tv,
                                                               C.App (expandExpr (ctx, tblG, phase, Stx.addScope (proc, scG)),
                                                                      [C.Var tv], toCoreSpan clSp),
                                                               build rest))
                                                     end
                                                   else
                                                     C.If (tExp,
                                                           expandSeqBody (tblG, List.map (fn x => Stx.addScope (x, scG)) b, clSp),
                                                           build rest)
                                               | _ =>
                                                   C.If (tExp,
                                                         expandSeqBody (tblG, List.map (fn x => Stx.addScope (x, scG)) b, clSp),
                                                         build rest)
                                             end
                                       | _ => fail (clSp, "guard: malformed clause")
                                     end
                               val _ = hasElse cs
                             in
                               build cs
                             end
                       val condBody =
                         compileGuardClauses (List.map (fn c => Stx.addScope (c, scG)) clauses)
                       val handlerBody =
                         C.App (
                           C.CallCC (C.Lam {
                             id = freshLamId ctx,
                             name = SOME "guard-k2",
                             span = gcsp,
                             clauses = [(C.Fixed 1, [innerK],
                               C.App (C.Var escapeK, [C.Lam {
                                 id = freshLamId ctx,
                                 name = NONE,
                                 span = gcsp,
                                 clauses = [(C.Fixed 0, [], condBody)]
                               }], gcsp))]
                           }, gcsp),
                           [], gcsp)
                     in
                       C.App (
                         C.CallCC (C.Lam {
                           id = freshLamId ctx,
                           name = SOME "guard-k1",
                           span = gcsp,
                           clauses = [(C.Fixed 1, [escapeK],
                             C.WithExnHandler (
                               C.Lam {
                                 id = freshLamId ctx,
                                 name = SOME "guard-handler",
                                 span = gcsp,
                                 clauses = [(C.Fixed 1, [exnStamp], handlerBody)]
                               },
                               C.Lam {
                                 id = freshLamId ctx,
                                 name = SOME "guard-body",
                                 span = gcsp,
                                 clauses = [(C.Fixed 0, [],
                                   C.Let ([(thunkRes, bodyCore)],
                                     C.App (C.Var escapeK, [C.Lam {
                                       id = freshLamId ctx,
                                       name = NONE,
                                       span = gcsp,
                                       clauses = [(C.Fixed 0, [], C.Var thunkRes)]
                                     }], gcsp)))]
                               },
                               gcsp))]
                         }, gcsp),
                         [], gcsp)
                     end
               | _ => fail (Stx.syntaxSourceSpan specS, "guard: expected (var clause ...)"))
        | [] => fail (gSp, "guard: malformed syntax")

      and evalCondExpandFeature (feat : Stx.stx) : bool =
        let
          val fsp = Stx.syntaxSourceSpan feat
          fun hasExt s =
            if String.isPrefix "srfi-" s then
              case Int.fromString (String.extract (s, 5, NONE)) of
                SOME n => D.hasSrfi (#cfg ctx, n)
              | NONE => false
            else false
          fun parseLibNameParts (libS : Stx.stx) : string list =
            case Stx.syntaxList libS of
              SOME [] => fail (Stx.syntaxSourceSpan libS, "cond-expand: library name cannot be empty")
            | SOME elems =>
                List.map (fn el =>
                  case Stx.identName el of
                    SOME id => id
                  | NONE =>
                      (case Stx.syntaxToDatum el of
                         Da.DNum (Da.LitReal (Da.LitExact (Da.ExInt n))) =>
                           if n >= 0 then IntInf.toString n
                           else fail (Stx.syntaxSourceSpan el, "cond-expand: invalid library name component")
                       | _ => fail (Stx.syntaxSourceSpan el, "cond-expand: invalid library name component"))) elems
            | NONE => fail (Stx.syntaxSourceSpan libS, "cond-expand: library name must be a list")
        in
          if Stx.isIdentifier feat then
            let val nm = Option.valOf (Stx.identName feat) in
              nm = "r7rs" orelse nm = "rscheme" orelse nm = "exact-closed"
              orelse nm = "exact-complex" orelse nm = "ieee-float"
              orelse nm = "full-unicode" orelse nm = "ratios"
              orelse nm = "posix" orelse nm = "little-endian"
              orelse hasExt nm
            end
          else
            case Stx.syntaxList feat of
              SOME [opId, sub] =>
                if Stx.isIdentifier opId andalso Stx.identName opId = SOME "not" then
                  not (evalCondExpandFeature sub)
                else if Stx.isIdentifier opId andalso Stx.identName opId = SOME "library" then
                  (!hasLibraryHook) (parseLibNameParts sub)
                else if Stx.isIdentifier opId andalso Stx.identName opId = SOME "and" then
                  evalCondExpandFeature sub
                else if Stx.isIdentifier opId andalso Stx.identName opId = SOME "or" then
                  evalCondExpandFeature sub
                else false
            | SOME (opId :: subs) =>
                if Stx.isIdentifier opId andalso Stx.identName opId = SOME "library" then
                  fail (fsp, "cond-expand: (library ...) expects 1 library name")
                else if Stx.isIdentifier opId andalso Stx.identName opId = SOME "not" then
                  fail (fsp, "cond-expand: (not ...) expects 1 feature requirement")
                else if Stx.isIdentifier opId andalso Stx.identName opId = SOME "and" then
                  List.all evalCondExpandFeature subs
                else if Stx.isIdentifier opId andalso Stx.identName opId = SOME "or" then
                  List.exists evalCondExpandFeature subs
                else false
            | _ => fail (fsp, "cond-expand: invalid feature requirement")
        end

      and expandCondExpand (clauses : Stx.stx list, ceSp : S.span) : C.core_exp =
        case clauses of
          [] => fail (ceSp, "cond-expand: no matching clause")
        | cl :: rest =>
            let val clSp = Stx.syntaxSourceSpan cl in
              case Stx.syntaxList cl of
                SOME (req :: body) =>
                  if (Stx.isIdentifier req andalso Stx.identName req = SOME "else")
                     orelse evalCondExpandFeature req then
                    if null body then C.Lit C.CVoid else expandSeq (body, clSp)
                  else expandCondExpand (rest, ceSp)
              | _ => fail (clSp, "cond-expand: malformed clause")
            end

      and compileAndEvalTransformer (rhs : Stx.stx) : macro_entry =
        let
          val rhsSp = Stx.syntaxSourceSpan rhs
          val rhsExp = expandExpr (ctx, tbl, phase + 1, rhs)
          val usedGlobals = collectReferencedGlobals rhsExp
          val prog : C.program = {globals = usedGlobals, init = rhsExp}
          val () = CL.check prog
            handle CL.LintError msg => fail (rhsSp, "transformer core lint failed: " ^ msg)
          val v = runInVm (ctx, rhsSp, tbl, phase + 1, prog)
          val (isVar, proc) =
            case v of
              I.VOpaque (EVarTrans p) => (true, p)
            | I.VProc _ => (false, v)
            | I.VCont _ => (false, v)
            | _ => fail (rhsSp, "syntax transformer must evaluate to a procedure or variable transformer")
          val mid = DynArray.length (#macros ctx)
          val entry = MacroEntry {
            id = mid,
            isVarTrans = isVar,
            proc = proc,
            program = prog,
            scopesUsed = []
          }
          val () = DynArray.push (#macros ctx, entry)
        in
          entry
        end

      and expandLetSyntax (isRec : bool, args : Stx.stx list, lsSp : S.span) : C.core_exp =
        case args of
          bindsS :: bodyStxs =>
            if null bodyStxs then fail (lsSp, "let-syntax: expected body")
            else
              let
                val pairs =
                  case Stx.syntaxList bindsS of
                    SOME ps =>
                      List.map (fn p =>
                        case Stx.syntaxList p of
                          SOME [id, rhs] =>
                            if Stx.isIdentifier id then (id, rhs)
                            else fail (Stx.syntaxSourceSpan id, "let-syntax: keyword must be an identifier")
                        | _ => fail (Stx.syntaxSourceSpan p, "let-syntax: invalid binding")) ps
                  | NONE => fail (Stx.syntaxSourceSpan bindsS, "let-syntax: expected binding list")
                val scLs = freshScope ctx
                val bindEntries = List.map (fn (id, rhs) => (Stx.addScope (id, scLs), rhs)) pairs
                fun checkDup [] = ()
                  | checkDup ((id, _) :: rest) =
                      if List.exists (fn (id2, _) => Stx.boundIdentifierEq (id, id2)) rest then
                        fail (Stx.syntaxSourceSpan id, "let-syntax: duplicate keyword " ^ Option.valOf (Stx.identName id))
                      else checkDup rest
                val () = checkDup bindEntries
                val tbl' =
                  if isRec then
                    let
                      val preSlots = List.map (fn (id, rhs) =>
                        let
                          val mid = DynArray.length (#macros ctx)
                          val () = DynArray.push (#macros ctx, MacroEntry {
                            id = mid,
                            isVarTrans = false,
                            proc = I.VVoid,
                            program = {globals = [], init = C.Lit C.CVoid},
                            scopesUsed = []
                          })
                        in
                          (id, rhs, mid)
                        end) bindEntries
                      val recTbl =
                        List.foldl (fn ((id, _, mid), t) =>
                          tableInsert (t, Option.valOf (Stx.identName id), phase,
                            Option.valOf (Stx.identScopes id),
                            {id = freshBindId ctx, kind = BindMacro mid, imported = false}))
                          tbl preSlots
                      val () =
                        List.app (fn (_, rhs, mid) =>
                          let
                            val rhsSp = Stx.syntaxSourceSpan rhs
                            val rhsExp = expandExpr (ctx, recTbl, phase + 1, Stx.addScope (rhs, scLs))
                            val prog : C.program = {globals = collectReferencedGlobals rhsExp, init = rhsExp}
                            val () = CL.check prog
                            val v = runInVm (ctx, rhsSp, recTbl, phase + 1, prog)
                            val (isVar, proc) =
                              case v of
                                I.VOpaque (EVarTrans p) => (true, p)
                              | I.VProc _ => (false, v)
                              | I.VCont _ => (false, v)
                              | _ => fail (rhsSp, "letrec-syntax transformer must evaluate to a procedure")
                          in
                            DynArray.update (#macros ctx, mid, MacroEntry {
                              id = mid,
                              isVarTrans = isVar,
                              proc = proc,
                              program = prog,
                              scopesUsed = []
                            })
                          end) preSlots
                    in
                      recTbl
                    end
                  else
                    let
                      val compiled = List.map (fn (id, rhs) => (id, compileAndEvalTransformer rhs)) bindEntries
                    in
                      List.foldl (fn ((id, MacroEntry {id = mid, ...}), t) =>
                        tableInsert (t, Option.valOf (Stx.identName id), phase,
                          Option.valOf (Stx.identScopes id),
                          {id = freshBindId ctx, kind = BindMacro mid, imported = false}))
                        tbl compiled
                    end
                val bodyWithSc = List.map (fn b => Stx.addScope (b, scLs)) bodyStxs
              in
                expandSeqBody (tbl', bodyWithSc, lsSp)
              end
        | [] => fail (lsSp, "let-syntax: malformed syntax")
    in
      if Stx.isIdentifier stx then
        let val sym = Option.valOf (Stx.identName stx) in
          case resolveIdent (tbl, #phasing (#cfg ctx), phase, stx) of
            NONE =>
              (case findOtherPhaseHint (tbl, sym, Option.valOf (Stx.identScopes stx), phase) of
                 SOME otherPh =>
                   fail (sp, "identifier used out of phase: " ^ sym ^
                             " (bound at phase " ^ Int.toString otherPh ^
                             ", referenced at phase " ^ Int.toString phase ^ ")")
               | NONE =>
                   fail (sp, "unbound identifier: " ^ sym))
          | SOME {kind = BindLex (stamp, _), ...} => C.Var stamp
          | SOME {kind = BindGlobal (lib, slot, _), ...} => C.Global (lib, slot)
          | SOME {kind = BindPrim (nm, ar), ...} => primValWrapper (ctx, nm, ar, sp)
          | SOME {kind = BindMacro mid, ...} =>
              let val MacroEntry {isVarTrans, proc, ...} = DynArray.sub (#macros ctx, mid) in
                if isVarTrans then
                  let
                    val scIntro = freshScope ctx
                    val inStx = Stx.flipScope (stx, scIntro)
                    val outStx = Stx.flipScope (applyTransformerInVm (ctx, sp, tbl, phase, proc, inStx), scIntro)
                  in
                    expandExpr (ctx, tbl, phase, outStx)
                  end
                else
                  fail (sp, "syntax keyword cannot be used as an expression: " ^ sym)
              end
          | SOME {kind = BindPatVar {name, ...}, ...} =>
              fail (sp, "pattern variable used outside syntax template: " ^ name)
          | SOME {kind = BindCore kw, ...} =>
              (case kw of
                 "force" =>
                   let val pVar = freshStamp ctx in
                     C.Lam {
                       id = freshLamId ctx,
                       name = SOME "force",
                       span = csp,
                       clauses = [(C.Fixed 1, [pVar],
                         C.If (C.PrimOp ("procedure?", [C.Var pVar], csp),
                               C.App (C.Var pVar, [], csp),
                               C.Var pVar))]
                     }
                   end
               | "call/cc" =>
                   let val pVar = freshStamp ctx in
                     C.Lam {
                       id = freshLamId ctx,
                       name = SOME kw,
                       span = csp,
                       clauses = [(C.Fixed 1, [pVar], C.CallCC (C.Var pVar, csp))]
                     }
                   end
               | "call-with-current-continuation" =>
                   let val pVar = freshStamp ctx in
                     C.Lam {
                       id = freshLamId ctx,
                       name = SOME kw,
                       span = csp,
                       clauses = [(C.Fixed 1, [pVar], C.CallCC (C.Var pVar, csp))]
                     }
                   end
               | "call-with-values" =>
                   let
                     val pVar = freshStamp ctx
                     val cVar = freshStamp ctx
                   in
                     C.Lam {
                       id = freshLamId ctx,
                       name = SOME kw,
                       span = csp,
                       clauses = [(C.Fixed 2, [pVar, cVar], C.CallWithValues (C.Var pVar, C.Var cVar, csp))]
                     }
                   end
               | "dynamic-wind" =>
                   let
                     val bVar = freshStamp ctx
                     val tVar = freshStamp ctx
                     val aVar = freshStamp ctx
                   in
                     C.Lam {
                       id = freshLamId ctx,
                       name = SOME kw,
                       span = csp,
                       clauses = [(C.Fixed 3, [bVar, tVar, aVar],
                                   C.DynamicWind (C.Var bVar, C.Var tVar, C.Var aVar, csp))]
                     }
                   end
               | "values" =>
                   let
                     fun mkFixed n =
                       let val ps = List.tabulate (n, fn _ => freshStamp ctx) in
                         (C.Fixed n, ps, C.Values (List.map C.Var ps))
                       end
                     val restVar = freshStamp ctx
                     val kVar = freshStamp ctx
                     val fallback =
                       (C.AtLeast 0, [restVar],
                         C.CallCC (
                           C.Lam {
                             id = freshLamId ctx,
                             name = SOME "values-k",
                             span = csp,
                             clauses = [(C.Fixed 1, [kVar], C.PrimOp ("apply", [C.Var kVar, C.Var restVar], csp))]
                           },
                           csp
                         ))
                   in
                     C.Lam {
                       id = freshLamId ctx,
                       name = SOME "values",
                       span = csp,
                       clauses = List.tabulate (9, mkFixed) @ [fallback]
                     }
                   end
               | "with-exception-handler" =>
                   let
                     val hVar = freshStamp ctx
                     val tVar = freshStamp ctx
                   in
                     C.Lam {
                       id = freshLamId ctx,
                       name = SOME kw,
                       span = csp,
                       clauses = [(C.Fixed 2, [hVar, tVar], C.WithExnHandler (C.Var hVar, C.Var tVar, csp))]
                     }
                   end
               | "raise" =>
                   let val eVar = freshStamp ctx in
                     C.Lam {
                       id = freshLamId ctx,
                       name = SOME kw,
                       span = csp,
                       clauses = [(C.Fixed 1, [eVar], C.Raise (C.Var eVar, csp))]
                     }
                   end
               | "raise-continuable" =>
                   let val eVar = freshStamp ctx in
                     C.Lam {
                       id = freshLamId ctx,
                       name = SOME kw,
                       span = csp,
                       clauses = [(C.Fixed 1, [eVar], C.RaiseContinuable (C.Var eVar, csp))]
                     }
                   end
               | _ => fail (sp, "syntactic keyword cannot be used as an expression: " ^ kw))
        end
      else
        case Stx.syntaxPair stx of
          SOME (opS, argsS) =>
            let
              val argsListOpt = Stx.syntaxList argsS
              fun invokeMacro (mid : int) : C.core_exp =
                let
                  val MacroEntry {proc, ...} = DynArray.sub (#macros ctx, mid)
                  val scIntro = freshScope ctx
                  val inStx = Stx.flipScope (stx, scIntro)
                  val outStx = Stx.flipScope (applyTransformerInVm (ctx, sp, tbl, phase, proc, inStx), scIntro)
                in
                  expandExpr (ctx, tbl, phase, outStx)
                end
            in
              if Stx.isIdentifier opS then
                case resolveIdent (tbl, #phasing (#cfg ctx), phase, opS) of
                  SOME {kind = BindMacro mid, ...} => invokeMacro mid
                | SOME {kind = BindCore kw, ...} =>
                    let
                      val args =
                        case argsListOpt of
                          SOME xs => xs
                        | NONE => fail (sp, kw ^ ": malformed improper list in special form")
                    in
                      case kw of
                        "quote" =>
                          (case args of
                             [d] => C.Lit (datumToConst (sp, Stx.syntaxToDatum d))
                           | _ => fail (sp, "quote expects 1 argument"))
                      | "lambda" =>
                          (case args of
                             formals :: body =>
                               if null body then fail (sp, "lambda expects body")
                               else
                                 let val cl = expandLambdaClause (formals, body, sp) in
                                   C.Lam {id = freshLamId ctx, name = NONE, clauses = [cl], span = csp}
                                 end
                           | _ => fail (sp, "lambda expects formals and body"))
                      | "case-lambda" =>
                          let
                            val clauses =
                              List.map (fn clS =>
                                case Stx.syntaxList clS of
                                  SOME (f :: b) =>
                                    if null b then fail (Stx.syntaxSourceSpan clS, "case-lambda: clause expects body")
                                    else expandLambdaClause (f, b, Stx.syntaxSourceSpan clS)
                                | _ => fail (Stx.syntaxSourceSpan clS, "case-lambda: malformed clause")) args
                          in
                            C.Lam {id = freshLamId ctx, name = NONE, clauses = clauses, span = csp}
                          end
                      | "if" =>
                          (case args of
                             [c, t] => C.If (expandExpr (ctx, tbl, phase, c), expandExpr (ctx, tbl, phase, t), C.Lit C.CVoid)
                           | [c, t, e] => C.If (expandExpr (ctx, tbl, phase, c), expandExpr (ctx, tbl, phase, t), expandExpr (ctx, tbl, phase, e))
                           | _ => fail (sp, "if expects 2 or 3 arguments"))
                      | "begin" =>
                          if null args then fail (sp, "begin: empty begin in expression context")
                          else expandSeq (args, sp)
                      | "set!" =>
                          (case args of
                             [lhs, rhs] =>
                               if not (Stx.isIdentifier lhs) then
                                 fail (Stx.syntaxSourceSpan lhs, "set!: expected identifier")
                               else
                                 let val sym = Option.valOf (Stx.identName lhs) in
                                   case resolveIdent (tbl, #phasing (#cfg ctx), phase, lhs) of
                                     SOME {kind = BindMacro mid, ...} =>
                                       let val MacroEntry {isVarTrans, proc, ...} = DynArray.sub (#macros ctx, mid) in
                                         if isVarTrans then
                                           let
                                             val scIntro = freshScope ctx
                                             val inStx = Stx.flipScope (stx, scIntro)
                                             val outStx = Stx.flipScope (applyTransformerInVm (ctx, sp, tbl, phase, proc, inStx), scIntro)
                                           in
                                             expandExpr (ctx, tbl, phase, outStx)
                                           end
                                         else fail (sp, "set!: cannot assign to syntax keyword " ^ sym)
                                       end
                                   | SOME {kind = BindLex (stamp, _), ...} =>
                                       C.SetVar (stamp, expandExpr (ctx, tbl, phase, rhs))
                                   | SOME {kind = BindGlobal (lib, slot, _), ...} =>
                                       C.SetGlobal (lib, slot, expandExpr (ctx, tbl, phase, rhs))
                                   | SOME _ => fail (sp, "set!: cannot assign to immutable binding " ^ sym)
                                   | NONE => fail (sp, "set!: unbound identifier " ^ sym)
                                 end
                           | _ => fail (sp, "set! expects 2 arguments"))
                      | "let" => expandLetForm (args, sp)
                      | "let*" => expandLetStarForm (args, sp)
                      | "letrec" => expandLetrecForm (false, args, sp)
                      | "letrec*" => expandLetrecForm (true, args, sp)
                      | "let-values" => expandLetValuesForm (false, args, sp)
                      | "let*-values" => expandLetValuesForm (true, args, sp)
                      | "let-syntax" => expandLetSyntax (false, args, sp)
                      | "letrec-syntax" => expandLetSyntax (true, args, sp)
                      | "cond" => expandCond args
                      | "case" =>
                          (case args of
                             k :: cs => expandCase (k, cs)
                           | [] => fail (sp, "case expects key expression"))
                      | "and" => expandAnd args
                      | "or" => expandOr args
                      | "when" =>
                          (case args of
                             test :: body =>
                               if null body then fail (sp, "when expects body")
                               else C.If (expandExpr (ctx, tbl, phase, test), expandSeq (body, sp), C.Lit C.CVoid)
                           | _ => fail (sp, "when expects test and body"))
                      | "unless" =>
                          (case args of
                             test :: body =>
                               if null body then fail (sp, "unless expects body")
                               else C.If (expandExpr (ctx, tbl, phase, test), C.Lit C.CVoid, expandSeq (body, sp))
                           | _ => fail (sp, "unless expects test and body"))
                      | "do" => expandDo (args, sp)
                      | "quasiquote" =>
                          (case args of
                             [t] => expandQuasiquote (t, 1)
                           | _ => fail (sp, "quasiquote expects 1 argument"))
                      | "guard" => expandGuard (args, sp)
                      | "assert" =>
                          (case args of
                             [e] =>
                               let val v = freshStamp ctx in
                                 C.Let ([(v, expandExpr (ctx, tbl, phase, e))],
                                   C.If (C.Var v, C.Var v,
                                         C.Raise (C.Lit (C.CStr "assertion-violation: assertion failed"), csp)))
                               end
                           | _ => fail (sp, "assert expects 1 argument"))
                      | "cond-expand" => expandCondExpand (args, sp)
                      | "syntax-rules" => expandSyntaxRules stx
                      | "identifier-syntax" => expandIdentifierSyntax stx
                      | "syntax-case" => expandSyntaxCase stx
                      | "with-syntax" => expandWithSyntax stx
                      | "syntax" =>
                          (case args of
                             [t] =>
                               let val ellipOpt = SOME (Stx.makeIdent ("...", Sc.empty, sp)) in
                                 expandTemplateWithTable (tbl, ellipOpt, t, 0, 0)
                               end
                           | _ => fail (sp, "syntax expects 1 argument"))
                      | "quasisyntax" =>
                          (case args of
                             [t] =>
                               let val ellipOpt = SOME (Stx.makeIdent ("...", Sc.empty, sp)) in
                                 expandTemplateWithTable (tbl, ellipOpt, t, 1, 0)
                               end
                           | _ => fail (sp, "quasisyntax expects 1 argument"))
                      | "syntax-error" =>
                          (case args of
                             msgS :: irrS =>
                               let
                                 val msgStr =
                                   case Stx.syntaxToDatum msgS of
                                     Da.DStr s => s
                                   | d => ScmPrint.formatDatum ScmPrint.Write d
                                 val irrStr =
                                   if null irrS then ""
                                   else ": " ^ String.concatWith " " (List.map Stx.formatStx irrS)
                               in
                                 fail (sp, msgStr ^ irrStr)
                               end
                           | [] => fail (sp, "syntax-error"))
                      | "values" =>
                          C.Values (List.map (fn a => expandExpr (ctx, tbl, phase, a)) args)
                      | "call-with-values" =>
                          (case args of
                             [p, c] => C.CallWithValues (expandExpr (ctx, tbl, phase, p), expandExpr (ctx, tbl, phase, c), csp)
                           | _ => fail (sp, "call-with-values expects 2 arguments"))
                      | "dynamic-wind" =>
                          (case args of
                             [b, t, a] =>
                               C.DynamicWind (expandExpr (ctx, tbl, phase, b),
                                              expandExpr (ctx, tbl, phase, t),
                                              expandExpr (ctx, tbl, phase, a), csp)
                           | _ => fail (sp, "dynamic-wind expects 3 arguments"))
                      | "with-exception-handler" =>
                          (case args of
                             [h, t] =>
                               C.WithExnHandler (expandExpr (ctx, tbl, phase, h), expandExpr (ctx, tbl, phase, t), csp)
                           | _ => fail (sp, "with-exception-handler expects 2 arguments"))
                      | "raise" =>
                          (case args of
                             [e] => C.Raise (expandExpr (ctx, tbl, phase, e), csp)
                           | _ => fail (sp, "raise expects 1 argument"))
                      | "raise-continuable" =>
                          (case args of
                             [e] => C.RaiseContinuable (expandExpr (ctx, tbl, phase, e), csp)
                           | _ => fail (sp, "raise-continuable expects 1 argument"))
                      | "call/cc" =>
                          (case args of
                             [p] => C.CallCC (expandExpr (ctx, tbl, phase, p), csp)
                           | _ => fail (sp, "call/cc expects 1 argument"))
                      | "call-with-current-continuation" =>
                          (case args of
                             [p] => C.CallCC (expandExpr (ctx, tbl, phase, p), csp)
                           | _ => fail (sp, "call-with-current-continuation expects 1 argument"))
                      | "delay" =>
                          (case args of
                             [e] =>
                               let
                                 val readyVar = freshStamp ctx
                                 val valVar = freshStamp ctx
                                 val tmpVar = freshStamp ctx
                                 val bodyExp = expandExpr (ctx, tbl, phase, e)
                               in
                                 C.Let ([(readyVar, C.Lit (C.CBool false)), (valVar, C.Lit (C.CBool false))],
                                   C.Lam {
                                     id = freshLamId ctx,
                                     name = SOME "promise",
                                     span = csp,
                                     clauses = [(C.Fixed 0, [],
                                       C.If (C.Var readyVar,
                                             C.Var valVar,
                                             C.Let ([(tmpVar, bodyExp)],
                                               C.If (C.Var readyVar,
                                                     C.Var valVar,
                                                     C.Begin [
                                                       C.SetVar (valVar, C.Var tmpVar),
                                                       C.SetVar (readyVar, C.Lit (C.CBool true)),
                                                       C.Var valVar
                                                     ]))))]
                                   })
                               end
                           | _ => fail (sp, "delay expects 1 argument"))
                      | "force" =>
                          (case args of
                             [e] =>
                               let val pVar = freshStamp ctx in
                                 C.Let ([(pVar, expandExpr (ctx, tbl, phase, e))],
                                   C.If (C.PrimOp ("procedure?", [C.Var pVar], csp),
                                         C.App (C.Var pVar, [], csp),
                                         C.Var pVar))
                               end
                           | _ => fail (sp, "force expects 1 argument"))
                      | "define" => fail (sp, "define not allowed in expression context")
                      | "define-syntax" => fail (sp, "define-syntax not allowed in expression context")
                      | "define-values" => fail (sp, "define-values not allowed in expression context")
                      | _ => fail (sp, "misplaced syntactic keyword: " ^ kw)
                    end
                | SOME {kind = BindPrim (nm, ar), ...} =>
                    let
                      val args =
                        case argsListOpt of
                          SOME xs => xs
                        | NONE => fail (sp, "improper application")
                      val argExps = List.map (fn a => expandExpr (ctx, tbl, phase, a)) args
                    in
                      if C.primOpAccepts (nm, List.length argExps) then
                        C.PrimOp (nm, argExps, csp)
                      else
                        C.App (primValWrapper (ctx, nm, ar, sp), argExps, csp)
                    end
                | _ =>
                    let
                      val args =
                        case argsListOpt of
                          SOME xs => xs
                        | NONE => fail (sp, "improper procedure application")
                    in
                      C.App (expandExpr (ctx, tbl, phase, opS),
                             List.map (fn a => expandExpr (ctx, tbl, phase, a)) args,
                             csp)
                    end
              else
                let
                  val args =
                    case argsListOpt of
                      SOME xs => xs
                    | NONE => fail (sp, "improper procedure application")
                in
                  C.App (expandExpr (ctx, tbl, phase, opS),
                         List.map (fn a => expandExpr (ctx, tbl, phase, a)) args,
                         csp)
                end
            end
        | NONE =>
            (* Non-pair, non-identifier datum: number, boolean, string, char, bytevector, etc. *)
            if Stx.isNull stx then
              fail (sp, "empty application () is not valid")
            else
              case Stx.syntaxVector stx of
                SOME _ =>
                  if #std (#cfg ctx) = D.R7rsSmall then
                    C.Lit (datumToConst (sp, Stx.syntaxToDatum stx))
                  else
                    fail (sp, "unquoted vector is not a valid expression in " ^ D.stdName (#std (#cfg ctx)))
              | NONE =>
                  C.Lit (datumToConst (sp, Stx.syntaxToDatum stx))
    end

  and expandTmplCore (
        ctx : expand_ctx,
        tbl : table,
        phase : int,
        ellipOpt : Stx.stx option,
        tmpl : Stx.stx,
        qqDepth : int,
        eDepth : int
      ) : C.core_exp =
    let
      fun isEllipsis s = isEllipsisId (ctx, tbl, phase, ellipOpt, s)

      fun collectPatVars (sub : Stx.stx, qqD : int, ellipOn : bool, baseD : int) : (int * int * string) list =
        let
          val found : (int * int * string) list ref = ref []
          fun addPV (stamp, d, nm) =
            if d > baseD andalso not (List.exists (fn (s0, _, _) => s0 = stamp) (!found)) then
              found := (stamp, d, nm) :: !found
            else ()
          fun walk (s : Stx.stx, qd : int, eo : bool) : unit =
            if Stx.isIdentifier s then
              (case resolveIdent (tbl, #phasing (#cfg ctx), phase, s) of
                 SOME {kind = BindPatVar {stamp, depth, name}, ...} =>
                   addPV (stamp, depth, name)
               | _ => ())
            else
              case Stx.syntaxPair s of
                SOME (carS, cdrS) =>
                  if eo andalso isEllipsis carS then
                    (case Stx.syntaxList cdrS of
                       SOME [inner] => walk (inner, qd, false)
                     | _ => ())
                  else if qd > 0 andalso (isCoreKw (ctx, tbl, phase, carS, "unsyntax")
                                          orelse isCoreKw (ctx, tbl, phase, carS, "unsyntax-splicing")) then
                    if qd = 1 then ()
                    else walk (cdrS, qd - 1, eo)
                  else if qd > 0 andalso isCoreKw (ctx, tbl, phase, carS, "quasisyntax") then
                    walk (cdrS, qd + 1, eo)
                  else (walk (carS, qd, eo); walk (cdrS, qd, eo))
              | NONE =>
                  case Stx.syntaxVector s of
                    SOME v => Vector.app (fn e => walk (e, qd, eo)) v
                  | NONE => ()
        in
          walk (sub, qqD, ellipOn);
          List.rev (!found)
        end

      fun go (s : Stx.stx, qd : int, eo : bool, ed : int, subst : (int * C.core_exp) list) : C.core_exp =
        let
          val ssp = Stx.syntaxSourceSpan s
          val scsp = toCoreSpan ssp
        in
          if Stx.isIdentifier s then
            if eo andalso isEllipsis s then
              fail (ssp, "misplaced ellipsis in syntax template")
            else
              case resolveIdent (tbl, #phasing (#cfg ctx), phase, s) of
                SOME {kind = BindPatVar {stamp, depth, name}, ...} =>
                  if ed < depth then
                    fail (ssp, "too few ellipses for pattern variable: " ^ name)
                  else if ed > depth then
                    fail (ssp, "too many ellipses for pattern variable: " ^ name)
                  else
                    (case List.find (fn (st, _) => st = stamp) subst of
                       SOME (_, e) => e
                     | NONE => C.Var stamp)
              | _ => emitStxConst (ssp, s)
          else
            case Stx.syntaxPair s of
              SOME (carS, cdrS) =>
                if eo andalso isEllipsis carS then
                  (case Stx.syntaxList cdrS of
                     SOME [escaped] => go (escaped, qd, false, ed, subst)
                   | _ => fail (ssp, "invalid ellipsis escape form in template"))
                else if qd > 0 andalso isCoreKw (ctx, tbl, phase, carS, "unsyntax") then
                  (case Stx.syntaxList cdrS of
                     SOME [exprS] =>
                       if qd = 1 then
                         C.App (expandSlotRef "$stx-ensure",
                                [expandExpr (ctx, tbl, phase, exprS), emitStxConst (ssp, carS)],
                                scsp)
                       else
                         C.App (expandSlotRef "$stx-mk-pair",
                                [emitStxConst (Stx.syntaxSourceSpan carS, carS),
                                 go (cdrS, qd - 1, eo, ed, subst),
                                 C.Lit (C.CStr (#file (#start ssp))),
                                 C.Lit (C.CInt (IntInf.fromInt (#line (#start ssp)))),
                                 C.Lit (C.CInt (IntInf.fromInt (#col (#start ssp))))],
                                scsp)
                   | _ => fail (ssp, "unsyntax expects 1 argument"))
                else if qd > 0 andalso isCoreKw (ctx, tbl, phase, carS, "unsyntax-splicing") then
                  if qd = 1 then
                    fail (ssp, "unsyntax-splicing used outside list or vector template")
                  else
                    C.App (expandSlotRef "$stx-mk-pair",
                           [emitStxConst (Stx.syntaxSourceSpan carS, carS),
                            go (cdrS, qd - 1, eo, ed, subst),
                            C.Lit (C.CStr (#file (#start ssp))),
                            C.Lit (C.CInt (IntInf.fromInt (#line (#start ssp)))),
                            C.Lit (C.CInt (IntInf.fromInt (#col (#start ssp))))],
                           scsp)
                else if qd > 0 andalso isCoreKw (ctx, tbl, phase, carS, "quasisyntax") then
                  C.App (expandSlotRef "$stx-mk-pair",
                         [emitStxConst (Stx.syntaxSourceSpan carS, carS),
                          go (cdrS, qd + 1, eo, ed, subst),
                          C.Lit (C.CStr (#file (#start ssp))),
                          C.Lit (C.CInt (IntInf.fromInt (#line (#start ssp)))),
                          C.Lit (C.CInt (IntInf.fromInt (#col (#start ssp))))],
                         scsp)
                else
                  goList (s, qd, eo, ed, subst)
            | NONE =>
                case Stx.syntaxVector s of
                  SOME v =>
                    let
                      val listStx = Stx.makeList (Vector.foldr op:: [] v, ssp)
                      val listCore = goList (listStx, qd, eo, ed, subst)
                    in
                      C.App (expandSlotRef "$stx-list->vec",
                             [listCore,
                              C.Lit (C.CStr (#file (#start ssp))),
                              C.Lit (C.CInt (IntInf.fromInt (#line (#start ssp)))),
                              C.Lit (C.CInt (IntInf.fromInt (#col (#start ssp))))],
                             scsp)
                    end
                | NONE => emitStxConst (ssp, s)
        end

      and goList (s : Stx.stx, qd : int, eo : bool, ed : int, subst : (int * C.core_exp) list) : C.core_exp =
        let
          val (elems, tail) = Stx.syntaxImproperList s
          fun buildElems [] = go (tail, qd, eo, ed, subst)
            | buildElems (el :: rest) =
                let
                  val elSp = Stx.syntaxSourceSpan el
                  val elCsp = toCoreSpan elSp
                  fun countEllipses (xs, n) =
                    case xs of
                      x :: xs' =>
                        if eo andalso isEllipsis x then countEllipses (xs', n + 1)
                        else (n, xs)
                    | [] => (n, [])
                  val (ellipCount, afterEllip) = countEllipses (rest, 0)
                in
                  if ellipCount > 0 then
                    let
                      val driven = collectPatVars (el, qd, eo, ed)
                      val () =
                        if null driven then
                          fail (elSp, "too many ellipses in syntax template")
                        else ()
                      fun wrapNested (0, curEd, curSubst) =
                            go (el, qd, eo, curEd, curSubst)
                        | wrapNested (k, curEd, curSubst) =
                            let
                              val iterVars = List.map (fn (st, d, nm) => (st, d, nm, freshStamp ctx)) driven
                              val listExps =
                                List.map (fn (st, _, _, _) =>
                                  case List.find (fn (s0, _) => s0 = st) curSubst of
                                    SOME (_, e) => e
                                  | NONE => C.Var st) iterVars
                              val bodySubst =
                                List.map (fn (st, _, _, p) => (st, C.Var p)) iterVars
                              val innerExp = wrapNested (k - 1, curEd + 1, bodySubst)
                              val mapFn =
                                C.Lam {
                                  id = freshLamId ctx,
                                  name = SOME "tmpl-rep",
                                  span = elCsp,
                                  clauses = [(C.Fixed (List.length iterVars),
                                              List.map #4 iterVars,
                                              innerExp)]
                                }
                              val boundLists = List.map (fn _ => freshStamp ctx) listExps
                              val listBindings = ListPair.zip (boundLists, listExps)
                              val lenCheck =
                                case boundLists of
                                  [] => C.App (expandSlotRef "map", [mapFn] @ List.map C.Var boundLists, elCsp)
                                | [_] => C.App (expandSlotRef "map", [mapFn] @ List.map C.Var boundLists, elCsp)
                                | l0 :: lrest =>
                                    let
                                      val len0 = freshStamp ctx
                                      fun checkAll [] =
                                            C.App (expandSlotRef "map", [mapFn] @ List.map C.Var boundLists, elCsp)
                                        | checkAll (li :: ls) =
                                            C.If (C.PrimOp ("=", [C.Var len0, C.PrimOp ("length", [C.Var li], elCsp)], elCsp),
                                                  checkAll ls,
                                                  C.App (expandSlotRef "syntax-violation",
                                                         [C.Lit (C.CBool false),
                                                          C.Lit (C.CStr "incompatible ellipsis match counts in template"),
                                                          emitStxConst (elSp, el)],
                                                         elCsp))
                                    in
                                      C.Let ([(len0, C.PrimOp ("length", [C.Var l0], elCsp))], checkAll lrest)
                                    end
                              val mapped = C.Let (listBindings, lenCheck)
                            in
                              if k = 1 then mapped
                              else C.PrimOp ("$apply", [expandSlotRef "append", mapped], elCsp)
                            end
                      val repListExp = wrapNested (ellipCount, ed, subst)
                      val tailExp = buildElems afterEllip
                    in
                      C.App (expandSlotRef "$stx-append", [repListExp, tailExp], elCsp)
                    end
                  else
                    case Stx.syntaxPair el of
                      SOME (elCar, elCdr) =>
                        if qd = 1 andalso isCoreKw (ctx, tbl, phase, elCar, "unsyntax-splicing") then
                          (case Stx.syntaxList elCdr of
                             SOME [splExpr] =>
                               let
                                 val splCore = expandExpr (ctx, tbl, phase, splExpr)
                                 val tailExp = buildElems rest
                               in
                                 C.App (expandSlotRef "$stx-splice-append", [splCore, tailExp], elCsp)
                               end
                           | _ => fail (elSp, "unsyntax-splicing expects 1 argument"))
                        else
                          let
                            val headExp = go (el, qd, eo, ed, subst)
                            val tailExp = buildElems rest
                          in
                            C.App (expandSlotRef "$stx-mk-pair",
                                   [headExp, tailExp,
                                    C.Lit (C.CStr (#file (#start elSp))),
                                    C.Lit (C.CInt (IntInf.fromInt (#line (#start elSp)))),
                                    C.Lit (C.CInt (IntInf.fromInt (#col (#start elSp))))],
                                   elCsp)
                          end
                    | NONE =>
                        let
                          val headExp = go (el, qd, eo, ed, subst)
                          val tailExp = buildElems rest
                        in
                          C.App (expandSlotRef "$stx-mk-pair",
                                 [headExp, tailExp,
                                  C.Lit (C.CStr (#file (#start elSp))),
                                  C.Lit (C.CInt (IntInf.fromInt (#line (#start elSp)))),
                                  C.Lit (C.CInt (IntInf.fromInt (#col (#start elSp))))],
                                 elCsp)
                        end
                end
        in
          buildElems elems
        end
    in
      go (tmpl, qqDepth, true, eDepth, [])
    end

  and collectReferencedGlobals (e : C.core_exp) : (C.lib_ref * int * string) list =
    let
      val seen : (C.lib_ref * int * string) StringMap.map ref = ref StringMap.empty
      fun addG (lib, slot) =
        let val k = C.libRefToString lib ^ "#" ^ Int.toString slot in
          if StringMap.member (!seen, k) then ()
          else seen := StringMap.insert (!seen, k, (lib, slot, #name lib))
        end
      fun walk exp =
        case exp of
          C.Lit _ => ()
        | C.Var _ => ()
        | C.Global (lib, slot) => addG (lib, slot)
        | C.SetVar (_, rhs) => walk rhs
        | C.SetGlobal (lib, slot, rhs) => (addG (lib, slot); walk rhs)
        | C.Lam {clauses, ...} => List.app (fn (_, _, b) => walk b) clauses
        | C.App (f, args, _) => (walk f; List.app walk args)
        | C.If (c, t, f) => (walk c; walk t; walk f)
        | C.Begin es => List.app walk es
        | C.Let (bs, b) => (List.app (fn (_, r) => walk r) bs; walk b)
        | C.LetrecStar (bs, b) => (List.app (fn (_, r) => walk r) bs; walk b)
        | C.PrimOp (_, args, _) => List.app walk args
        | C.CallCC (f, _) => walk f
        | C.Values es => List.app walk es
        | C.CallWithValues (p, c, _) => (walk p; walk c)
        | C.DynamicWind (b, t, a, _) => (walk b; walk t; walk a)
        | C.WithExnHandler (h, t, _) => (walk h; walk t)
        | C.Raise (ex, _) => walk ex
        | C.RaiseContinuable (ex, _) => walk ex
      val () = walk e
    in
      StringMap.listItems (!seen)
    end

  (* ---- Internal definition body splicing (Flatt 2016 §4 use-site scopes) ---- *)

  and expandBody (
        ctx : expand_ctx,
        tbl0 : table,
        phase : int,
        forms0 : Stx.stx list,
        bodySp : S.span
      ) : C.core_exp =
    let
      val scInside = freshScope ctx
      val useSiteScopes : Sc.scope list ref = ref []
      val tblRef : table ref = ref tbl0

      fun addDefScopes (s : Stx.stx) : Stx.stx = Stx.addScope (s, scInside)

      datatype body_item =
          DefVal of Stx.stx * Stx.stx * table
        | DefMulti of Stx.stx * Stx.stx * table
        | ExprItem of Stx.stx * table

      val items : body_item list ref = ref []
      val seenExpr = ref false

      fun stripUseSites (id : Stx.stx) : Stx.stx =
        Stx.removeScopes (id, Sc.fromList (!useSiteScopes))

      fun invokeInDefCtx (mid : int, form : Stx.stx) : Stx.stx =
        let
          val MacroEntry {proc, ...} = DynArray.sub (#macros ctx, mid)
          val sp = Stx.syntaxSourceSpan form
          val scUse = freshScope ctx
          val () = useSiteScopes := scUse :: !useSiteScopes
          val scIntro = freshScope ctx
          val inStx = Stx.flipScope (Stx.useSiteScope (form, scUse), scIntro)
          val outStx = Stx.flipScope (applyTransformerInVm (ctx, sp, !tblRef, phase, proc, inStx), scIntro)
        in
          outStx
        end

      fun evalDefSyntaxRhs (rhs : Stx.stx) : int =
        let
          val rhsSp = Stx.syntaxSourceSpan rhs
          val rhsExp = expandExpr (ctx, !tblRef, phase + 1, rhs)
          val prog : C.program = {globals = collectReferencedGlobals rhsExp, init = rhsExp}
          val () = CL.check prog
          val v = runInVm (ctx, rhsSp, !tblRef, phase + 1, prog)
          val (isVar, proc) =
            case v of
              I.VOpaque (EVarTrans p) => (true, p)
            | I.VProc _ => (false, v)
            | I.VCont _ => (false, v)
            | _ => fail (rhsSp, "define-syntax: transformer must evaluate to a procedure")
          val mid = DynArray.length (#macros ctx)
          val () = DynArray.push (#macros ctx, MacroEntry {
            id = mid,
            isVarTrans = isVar,
            proc = proc,
            program = prog,
            scopesUsed = []
          })
        in
          mid
        end

      fun parseDefine (args : Stx.stx list, dSp : S.span) : Stx.stx * Stx.stx =
        case args of
          [id, rhs] =>
            if Stx.isIdentifier id then (id, rhs)
            else
              (case Stx.syntaxPair id of
                 SOME (fnId, formals) =>
                   if Stx.isIdentifier fnId then
                     let val lamS = Stx.makeList ([Stx.makeIdent ("lambda", Sc.empty, dSp), formals, rhs], dSp) in
                       (fnId, lamS)
                     end
                   else fail (Stx.syntaxSourceSpan fnId, "define: expected function name identifier")
               | NONE => fail (Stx.syntaxSourceSpan id, "define: expected identifier or signature"))
        | (sigS :: rhs1 :: rest) =>
            (case Stx.syntaxPair sigS of
               SOME (fnId, formals) =>
                 if Stx.isIdentifier fnId then
                   let
                     val lamKw = Stx.makeIdent ("lambda", Sc.empty, dSp)
                     val lamS = Stx.makeList (lamKw :: formals :: rhs1 :: rest, dSp)
                   in
                     (fnId, lamS)
                   end
                 else fail (Stx.syntaxSourceSpan fnId, "define: expected function name identifier")
             | NONE => fail (dSp, "define: expected 2 arguments"))
        | [id] =>
            if Stx.isIdentifier id andalso #std (#cfg ctx) = D.R6rs then
              (id, Stx.makeList ([Stx.makeIdent ("void", Sc.empty, dSp)], dSp))
            else fail (dSp, "define: expected initializer expression")
        | [] => fail (dSp, "define: malformed syntax")

      fun pass1 (f : Stx.stx, localTblRef : table ref) : unit =
        let
          val fsp = Stx.syntaxSourceSpan f
          val curTbl = !localTblRef
          fun checkNotAfterExpr what =
            if !seenExpr then fail (fsp, what ^ " not allowed after expression in body")
            else ()
        in
          case Stx.syntaxPair f of
            SOME (opS, argsS) =>
              if Stx.isIdentifier opS then
                case resolveIdent (curTbl, #phasing (#cfg ctx), phase, opS) of
                  SOME {kind = BindMacro mid, ...} =>
                    pass1 (invokeInDefCtx (mid, f), localTblRef)
                | SOME {kind = BindCore "begin", ...} =>
                    (case Stx.syntaxList argsS of
                       SOME subs => List.app (fn sub => pass1 (sub, localTblRef)) subs
                     | NONE => fail (fsp, "begin: malformed syntax"))
                | SOME {kind = BindCore "define", ...} =>
                    (checkNotAfterExpr "define";
                     case Stx.syntaxList argsS of
                       SOME args =>
                         let val (lhs, rhs) = parseDefine (args, fsp) in
                           items := DefVal (lhs, rhs, curTbl) :: !items
                         end
                     | NONE => fail (fsp, "define: malformed syntax"))
                | SOME {kind = BindCore "define-values", ...} =>
                    (checkNotAfterExpr "define-values";
                     case Stx.syntaxList argsS of
                       SOME [formals, rhs] =>
                         items := DefMulti (formals, rhs, curTbl) :: !items
                     | _ => fail (fsp, "define-values: expected formals and expression"))
                | SOME {kind = BindCore "define-syntax", ...} =>
                    (checkNotAfterExpr "define-syntax";
                     case Stx.syntaxList argsS of
                       SOME [id, rhs] =>
                         if not (Stx.isIdentifier id) then
                           fail (Stx.syntaxSourceSpan id, "define-syntax: expected identifier")
                         else
                           let
                             val idClean = stripUseSites id
                             val prevTbl = !tblRef
                             val () = tblRef := curTbl
                             val mid = evalDefSyntaxRhs rhs
                             val () = tblRef := prevTbl
                             val nm = Option.valOf (Stx.identName idClean)
                             val scs = Option.valOf (Stx.identScopes idClean)
                             val b : binding = {id = freshBindId ctx, kind = BindMacro mid, imported = false}
                           in
                             localTblRef := tableInsert (!localTblRef, nm, phase, scs, b);
                             if localTblRef <> tblRef then
                               tblRef := tableInsert (!tblRef, nm, phase, scs, b)
                             else ()
                           end
                     | _ => fail (fsp, "define-syntax: expected identifier and transformer"))
                | SOME {kind = BindCore "let-syntax", ...} =>
                    (case Stx.syntaxList argsS of
                       SOME (bindsS :: subs) =>
                         let
                           val pairs =
                             case Stx.syntaxList bindsS of
                               SOME ps =>
                                 List.map (fn p =>
                                   case Stx.syntaxList p of
                                     SOME [id, rhs] =>
                                       if Stx.isIdentifier id then (id, rhs)
                                       else fail (Stx.syntaxSourceSpan id, "let-syntax: expected identifier")
                                   | _ => fail (Stx.syntaxSourceSpan p, "let-syntax: invalid binding")) ps
                             | NONE => fail (Stx.syntaxSourceSpan bindsS, "let-syntax: expected binding list")
                           val scLs = freshScope ctx
                           val () = useSiteScopes := scLs :: !useSiteScopes
                           val prevTbl = !tblRef
                           val () = tblRef := curTbl
                           val compiled = List.map (fn (id, rhs) => (Stx.addScope (id, scLs), evalDefSyntaxRhs rhs)) pairs
                           val () = tblRef := prevTbl
                           val innerTbl =
                             List.foldl (fn ((id, mid), t) =>
                               tableInsert (t, Option.valOf (Stx.identName id), phase,
                                 Option.valOf (Stx.identScopes id),
                                 {id = freshBindId ctx, kind = BindMacro mid, imported = false}))
                               curTbl compiled
                           val innerRef = ref innerTbl
                         in
                           List.app (fn sub => pass1 (Stx.addScope (sub, scLs), innerRef)) subs
                         end
                     | _ => fail (fsp, "let-syntax: malformed syntax"))
                | SOME {kind = BindCore "letrec-syntax", ...} =>
                    (case Stx.syntaxList argsS of
                       SOME (bindsS :: subs) =>
                         let
                           val pairs =
                             case Stx.syntaxList bindsS of
                               SOME ps =>
                                 List.map (fn p =>
                                   case Stx.syntaxList p of
                                     SOME [id, rhs] =>
                                       if Stx.isIdentifier id then (id, rhs)
                                       else fail (Stx.syntaxSourceSpan id, "letrec-syntax: expected identifier")
                                   | _ => fail (Stx.syntaxSourceSpan p, "letrec-syntax: invalid binding")) ps
                             | NONE => fail (Stx.syntaxSourceSpan bindsS, "letrec-syntax: expected binding list")
                           val scLs = freshScope ctx
                           val () = useSiteScopes := scLs :: !useSiteScopes
                           val pre = List.map (fn (id, rhs) =>
                             let
                               val mid = DynArray.length (#macros ctx)
                               val () = DynArray.push (#macros ctx, MacroEntry {
                                 id = mid, isVarTrans = false, proc = I.VVoid,
                                 program = {globals = [], init = C.Lit C.CVoid}, scopesUsed = []
                               })
                             in
                               (Stx.addScope (id, scLs), rhs, mid)
                             end) pairs
                           val innerTbl =
                             List.foldl (fn ((id, _, mid), t) =>
                               tableInsert (t, Option.valOf (Stx.identName id), phase,
                                 Option.valOf (Stx.identScopes id),
                                 {id = freshBindId ctx, kind = BindMacro mid, imported = false}))
                               curTbl pre
                           val prevTbl = !tblRef
                           val () = tblRef := innerTbl
                           val () =
                             List.app (fn (_, rhs, mid) =>
                               let
                                 val midNew = evalDefSyntaxRhs (Stx.addScope (rhs, scLs))
                                 val entry = DynArray.sub (#macros ctx, midNew)
                               in
                                 DynArray.update (#macros ctx, mid, entry)
                               end) pre
                           val () = tblRef := prevTbl
                           val innerRef = ref innerTbl
                         in
                           List.app (fn sub => pass1 (Stx.addScope (sub, scLs), innerRef)) subs
                         end
                     | _ => fail (fsp, "letrec-syntax: malformed syntax"))
                | _ => (
                    seenExpr := true;
                    items := ExprItem (f, curTbl) :: !items
                  )
              else (
                seenExpr := true;
                items := ExprItem (f, curTbl) :: !items
              )
          | NONE => (
              seenExpr := true;
              items := ExprItem (f, curTbl) :: !items
            )
        end

      val () = List.app (fn f => pass1 (addDefScopes f, tblRef)) forms0
      val revItems = List.rev (!items)

      (* Partition into definitions and trailing expressions *)
      val defVarEntries : (Stx.stx * int * Stx.stx * table) list ref = ref []
      val multiDefs : (Stx.stx * Stx.stx * table) list ref = ref []
      val exprItems : (Stx.stx * table) list ref = ref []

      val () =
        List.app (fn item =>
          case item of
            DefVal (lhs, rhs, t) =>
              let
                val cleanLhs = stripUseSites lhs
                val st = freshStamp ctx
              in
                defVarEntries := (cleanLhs, st, rhs, t) :: !defVarEntries
              end
          | DefMulti (formals, rhs, t) =>
              multiDefs := (formals, rhs, t) :: !multiDefs
          | ExprItem (e, t) => exprItems := (e, t) :: !exprItems
        ) revItems

      val defsList = List.rev (!defVarEntries)
      val multiList = List.rev (!multiDefs)
      val exprList = List.rev (!exprItems)

      val () =
        if null exprList then fail (bodySp, "body must contain at least one expression")
        else ()

      (* Check duplicate definition binders *)
      val () =
        let
          fun checkDup [] = ()
            | checkDup ((id, _, _, _) :: rest) =
                if List.exists (fn (id2, _, _, _) => Stx.boundIdentifierEq (id, id2)) rest then
                  fail (Stx.syntaxSourceSpan id, "duplicate internal definition: " ^ Option.valOf (Stx.identName id))
                else checkDup rest
        in
          checkDup defsList
        end

      (* Bind all defined variables into the respective tables (note: also into !tblRef) *)
      fun bindDefsInto (t0 : table) : table =
        let
          val t1 =
            List.foldl (fn ((id, st, _, _), t) =>
              let val nm = Option.valOf (Stx.identName id) in
                tableInsert (t, nm, phase, Option.valOf (Stx.identScopes id),
                  {id = freshBindId ctx, kind = BindLex (st, nm), imported = false})
              end) t0 defsList
        in
          t1
        end

      (* Also support define-values inside bodies *)
      val multiParsed =
        List.map (fn (formals, rhs, t) =>
          let
            val (req, tail) = Stx.syntaxImproperList formals
            val allIds =
              if Stx.isNull tail then req
              else if Stx.isIdentifier tail then req @ [tail]
              else fail (Stx.syntaxSourceSpan tail, "define-values: invalid rest parameter")
            val cleanIds =
              List.map (fn id =>
                if Stx.isIdentifier id then (stripUseSites id, freshStamp ctx)
                else fail (Stx.syntaxSourceSpan id, "define-values: expected identifier")) allIds
            val ar = if Stx.isNull tail then C.Fixed (List.length req) else C.AtLeast (List.length req)
          in
            (ar, cleanIds, rhs, t)
          end) multiList

      fun bindAllInto (t0 : table) : table =
        let
          val t1 = bindDefsInto t0
        in
          List.foldl (fn ((_, idStamps, _, _), t) =>
            List.foldl (fn ((id, st), acc) =>
              let val nm = Option.valOf (Stx.identName id) in
                tableInsert (acc, nm, phase, Option.valOf (Stx.identScopes id),
                  {id = freshBindId ctx, kind = BindLex (st, nm), imported = false})
              end) t idStamps) t1 multiParsed
        end

      (* Note: any item captured inside a `let-syntax` scope still has `curTbl` macros + all body defs *)
      fun mergeTables (baseTbl : table, extraTbl : table) : table =
        let
          val merged = ref baseTbl
        in
          StringMap.appi (fn (sym, phMap) =>
            IntMap.appi (fn (ph, entries) =>
              List.app (fn (scs, b) =>
                merged := tableInsert (!merged, sym, ph, scs, b)) entries
            ) phMap
          ) extraTbl;
          !merged
        end

      (* Expand body expressions in reverse order, wrapping multi-value defs if present *)
      val bodyExprs =
        List.map (fn (e, t) => expandExpr (ctx, bindAllInto t, phase, e)) exprList
      val bodySeq =
        case bodyExprs of
          [e] => e
        | es => C.Begin es

      val withMulti =
        if null multiParsed then bodySeq
        else
          let
            val allMultiBindings =
              List.concat (List.map (fn (_, idStamps, _, _) =>
                List.map (fn (_, st) => (st, C.Lit C.CVoid)) idStamps) multiParsed)
            val setSteps =
              List.map (fn (ar, idStamps, rhs, t) =>
                let
                  val tFull = bindAllInto t
                  val rhsExp = expandExpr (ctx, tFull, phase, rhs)
                  val tmpParams = List.map (fn _ => freshStamp ctx) idStamps
                  val sets =
                    ListPair.map (fn ((_, st), p) => C.SetVar (st, C.Var p)) (idStamps, tmpParams)
                in
                  C.CallWithValues (
                    C.Lam {id = freshLamId ctx, name = NONE, span = toCoreSpan bodySp,
                           clauses = [(C.Fixed 0, [], rhsExp)]},
                    C.Lam {id = freshLamId ctx, name = NONE, span = toCoreSpan bodySp,
                           clauses = [(ar, tmpParams, C.Begin (sets @ [C.Lit C.CVoid]))]},
                    toCoreSpan bodySp)
                end) multiParsed
            val _ = mergeTables
          in
            C.LetrecStar (allMultiBindings, C.Begin (setSteps @ [bodySeq]))
          end

      val recBinds =
        List.map (fn (_, st, rhs, t) =>
          (st, expandExpr (ctx, bindAllInto t, phase, rhs))) defsList
    in
      if null recBinds then withMulti
      else C.LetrecStar (recBinds, withMulti)
    end

  (* ---- Single-step expansion (`expand1`) and syntax-to-syntax expansion (`expandToSyntax`) ---- *)

  fun expand1 ({ctx, table, ...} : env, stx : Stx.stx) : Stx.stx * bool =
    let
      val sp = Stx.syntaxSourceSpan stx
    in
      if Stx.isIdentifier stx then
        case resolveIdent (table, #phasing (#cfg ctx), 0, stx) of
          SOME {kind = BindMacro mid, ...} =>
            let val MacroEntry {isVarTrans, proc, ...} = DynArray.sub (#macros ctx, mid) in
              if isVarTrans then
                let
                  val scIntro = freshScope ctx
                  val inStx = Stx.flipScope (stx, scIntro)
                  val outStx = Stx.flipScope (applyTransformerInVm (ctx, sp, table, 0, proc, inStx), scIntro)
                in
                  (outStx, true)
                end
              else (stx, false)
            end
        | _ => (stx, false)
      else
        case Stx.syntaxPair stx of
          SOME (opS, argsS) =>
            if Stx.isIdentifier opS then
              case resolveIdent (table, #phasing (#cfg ctx), 0, opS) of
                SOME {kind = BindMacro mid, ...} =>
                  let
                    val MacroEntry {proc, ...} = DynArray.sub (#macros ctx, mid)
                    val scIntro = freshScope ctx
                    val inStx = Stx.flipScope (stx, scIntro)
                    val outStx = Stx.flipScope (applyTransformerInVm (ctx, sp, table, 0, proc, inStx), scIntro)
                  in
                    (outStx, true)
                  end
              | SOME {kind = BindCore "set!", ...} =>
                  (case Stx.syntaxList argsS of
                     SOME [lhs, _] =>
                       if Stx.isIdentifier lhs then
                         (case resolveIdent (table, #phasing (#cfg ctx), 0, lhs) of
                            SOME {kind = BindMacro mid, ...} =>
                              let val MacroEntry {isVarTrans, proc, ...} = DynArray.sub (#macros ctx, mid) in
                                if isVarTrans then
                                  let
                                    val scIntro = freshScope ctx
                                    val inStx = Stx.flipScope (stx, scIntro)
                                    val outStx = Stx.flipScope (applyTransformerInVm (ctx, sp, table, 0, proc, inStx), scIntro)
                                  in
                                    (outStx, true)
                                  end
                                else (stx, false)
                              end
                          | _ => (stx, false))
                       else (stx, false)
                   | _ => (stx, false))
              | _ => (stx, false)
            else (stx, false)
        | NONE => (stx, false)
    end

  fun expandToSyntax (e as {ctx, table, ...} : env, stx : Stx.stx) : Stx.stx =
    let
      fun go (tbl : table, phase : int, s : Stx.stx) : Stx.stx =
        let val sp = Stx.syntaxSourceSpan s in
          if Stx.isIdentifier s then
            case resolveIdent (tbl, #phasing (#cfg ctx), phase, s) of
              SOME {kind = BindMacro mid, ...} =>
                let val MacroEntry {isVarTrans, proc, ...} = DynArray.sub (#macros ctx, mid) in
                  if isVarTrans then
                    let
                      val scIntro = freshScope ctx
                      val inStx = Stx.flipScope (s, scIntro)
                      val outStx = Stx.flipScope (applyTransformerInVm (ctx, sp, tbl, phase, proc, inStx), scIntro)
                    in
                      go (tbl, phase, outStx)
                    end
                  else s
                end
            | _ => s
          else
            case Stx.syntaxPair s of
              SOME (opS, argsS) =>
                if Stx.isIdentifier opS then
                  case resolveIdent (tbl, #phasing (#cfg ctx), phase, opS) of
                    SOME {kind = BindMacro mid, ...} =>
                      let
                        val MacroEntry {proc, ...} = DynArray.sub (#macros ctx, mid)
                        val scIntro = freshScope ctx
                        val inStx = Stx.flipScope (s, scIntro)
                        val outStx = Stx.flipScope (applyTransformerInVm (ctx, sp, tbl, phase, proc, inStx), scIntro)
                      in
                        go (tbl, phase, outStx)
                      end
                  | SOME {kind = BindCore "quote", ...} => s
                  | SOME {kind = BindCore "set!", ...} =>
                      (case Stx.syntaxList argsS of
                         SOME [lhs, rhs] =>
                           (case (Stx.isIdentifier lhs, resolveIdent (tbl, #phasing (#cfg ctx), phase, lhs)) of
                              (true, SOME {kind = BindMacro mid, ...}) =>
                                let val MacroEntry {isVarTrans, proc, ...} = DynArray.sub (#macros ctx, mid) in
                                  if isVarTrans then
                                    let
                                      val scIntro = freshScope ctx
                                      val inStx = Stx.flipScope (s, scIntro)
                                      val outStx = Stx.flipScope (applyTransformerInVm (ctx, sp, tbl, phase, proc, inStx), scIntro)
                                    in
                                      go (tbl, phase, outStx)
                                    end
                                  else s
                                end
                            | _ => Stx.makeList ([opS, lhs, go (tbl, phase, rhs)], sp))
                       | _ => s)
                  | SOME {kind = BindCore "lambda", ...} =>
                      (case Stx.syntaxList argsS of
                         SOME (formals :: body) =>
                           let
                             val scLam = freshScope ctx
                             val (req, tail) = Stx.syntaxImproperList formals
                             val allIds = if Stx.isNull tail then req else req @ [tail]
                             val tbl' =
                               List.foldl (fn (p, t) =>
                                 case Stx.identName p of
                                   SOME nm =>
                                     let val pSc = Stx.addScope (p, scLam) in
                                       tableInsert (t, nm, phase, Option.valOf (Stx.identScopes pSc),
                                         {id = freshBindId ctx, kind = BindLex (freshStamp ctx, nm), imported = false})
                                     end
                                 | NONE => t) tbl allIds
                             val body' = List.map (fn b => go (tbl', phase, Stx.addScope (b, scLam))) body
                           in
                             Stx.makeList (opS :: Stx.addScope (formals, scLam) :: body', sp)
                           end
                       | _ => s)
                  | SOME {kind = BindCore "if", ...} =>
                      (case Stx.syntaxList argsS of
                         SOME es => Stx.makeList (opS :: List.map (fn x => go (tbl, phase, x)) es, sp)
                       | NONE => s)
                  | SOME {kind = BindCore "begin", ...} =>
                      (case Stx.syntaxList argsS of
                         SOME es => Stx.makeList (opS :: List.map (fn x => go (tbl, phase, x)) es, sp)
                       | NONE => s)
                  | SOME {kind = BindCore _, ...} =>
                      (* Other core forms: keep structure or expand subforms *)
                      s
                  | _ =>
                      (case Stx.syntaxList argsS of
                         SOME args => Stx.makeList (go (tbl, phase, opS) :: List.map (fn x => go (tbl, phase, x)) args, sp)
                       | NONE => s)
                else
                  (case Stx.syntaxList argsS of
                     SOME args => Stx.makeList (go (tbl, phase, opS) :: List.map (fn x => go (tbl, phase, x)) args, sp)
                   | NONE => s)
            | NONE => s
        end
      val _ = e
    in
      go (table, 0, stx)
    end

  (* ---- Top-level program expansion ---- *)

  fun expand ({ctx, table, maxImpScope} : env, forms : Stx.stx list) : expand_result =
    let
      val scTop = freshScope ctx
      val useSiteScopes : Sc.scope list ref = ref []
      val tblRef : table ref = ref table

      datatype top_item =
          TopDef of Stx.stx * int * Stx.stx * table
        | TopMultiDef of C.arity * (Stx.stx * int) list * Stx.stx * table
        | TopExpr of Stx.stx * table

      val items : top_item list ref = ref []
      val topDefs : (Stx.stx * int) list ref = ref []

      fun stripUseSites (id : Stx.stx) : Stx.stx =
        Stx.removeScopes (id, Sc.fromList (!useSiteScopes))

      fun invokeTopMacro (mid : int, form : Stx.stx) : Stx.stx =
        let
          val MacroEntry {proc, ...} = DynArray.sub (#macros ctx, mid)
          val sp = Stx.syntaxSourceSpan form
          val scUse = freshScope ctx
          val () = useSiteScopes := scUse :: !useSiteScopes
          val scIntro = freshScope ctx
          val inStx = Stx.flipScope (Stx.useSiteScope (form, scUse), scIntro)
        in
          Stx.flipScope (applyTransformerInVm (ctx, sp, !tblRef, 0, proc, inStx), scIntro)
        end

      fun evalTopSyntax (rhs : Stx.stx, curTbl : table) : int =
        let
          val rhsSp = Stx.syntaxSourceSpan rhs
          val rhsExp = expandExpr (ctx, curTbl, 1, rhs)
          val prog : C.program = {globals = collectReferencedGlobals rhsExp, init = rhsExp}
          val () = CL.check prog
            handle CL.LintError msg => fail (rhsSp, "transformer core lint failed: " ^ msg)
          val v = runInVm (ctx, rhsSp, curTbl, 1, prog)
          val (isVar, proc) =
            case v of
              I.VOpaque (EVarTrans p) => (true, p)
            | I.VProc _ => (false, v)
            | I.VCont _ => (false, v)
            | _ => fail (rhsSp, "define-syntax: transformer must evaluate to a procedure")
          val mid = DynArray.length (#macros ctx)
          val () = DynArray.push (#macros ctx, MacroEntry {
            id = mid,
            isVarTrans = isVar,
            proc = proc,
            program = prog,
            scopesUsed = []
          })
        in
          mid
        end

      fun parseDefine (args : Stx.stx list, dSp : S.span) : Stx.stx * Stx.stx =
        case args of
          [id, rhs] =>
            if Stx.isIdentifier id then (id, rhs)
            else
              (case Stx.syntaxPair id of
                 SOME (fnId, formals) =>
                   if Stx.isIdentifier fnId then
                     (fnId, Stx.makeList ([Stx.makeIdent ("lambda", Sc.empty, dSp), formals, rhs], dSp))
                   else fail (Stx.syntaxSourceSpan fnId, "define: expected identifier")
               | NONE => fail (Stx.syntaxSourceSpan id, "define: expected identifier"))
        | (sigS :: rhs1 :: rest) =>
            (case Stx.syntaxPair sigS of
               SOME (fnId, formals) =>
                 if Stx.isIdentifier fnId then
                   (fnId, Stx.makeList (Stx.makeIdent ("lambda", Sc.empty, dSp) :: formals :: rhs1 :: rest, dSp))
                 else fail (Stx.syntaxSourceSpan fnId, "define: expected identifier")
             | NONE => fail (dSp, "define: expected 2 arguments"))
        | [id] =>
            if Stx.isIdentifier id andalso #std (#cfg ctx) = D.R6rs then
              (id, Stx.makeList ([Stx.makeIdent ("void", Sc.empty, dSp)], dSp))
            else fail (dSp, "define: expected initializer expression")
        | [] => fail (dSp, "define: malformed syntax")

      fun pass1 (f : Stx.stx, localTblRef : table ref) : unit =
        let
          val fsp = Stx.syntaxSourceSpan f
          val curTbl = !localTblRef
        in
          case Stx.syntaxPair f of
            SOME (opS, argsS) =>
              if Stx.isIdentifier opS then
                case resolveIdent (curTbl, #phasing (#cfg ctx), 0, opS) of
                  SOME {kind = BindMacro mid, ...} =>
                    pass1 (invokeTopMacro (mid, f), localTblRef)
                | SOME {kind = BindCore "begin", ...} =>
                    (case Stx.syntaxList argsS of
                       SOME subs => List.app (fn sub => pass1 (sub, localTblRef)) subs
                     | NONE => fail (fsp, "begin: malformed syntax"))
                | SOME {kind = BindCore "define", ...} =>
                    (case Stx.syntaxList argsS of
                       SOME args =>
                         let
                           val (lhs0, rhs) = parseDefine (args, fsp)
                           val lhs = stripUseSites lhs0
                           val nm = Option.valOf (Stx.identName lhs)
                           val scs = Option.valOf (Stx.identScopes lhs)
                           val st = freshStamp ctx
                           val b : binding = {id = freshBindId ctx, kind = BindLex (st, nm), imported = false}
                         in
                           localTblRef := tableInsert (!localTblRef, nm, 0, scs, b);
                           if localTblRef <> tblRef then
                             tblRef := tableInsert (!tblRef, nm, 0, scs, b)
                           else ();
                           topDefs := (lhs, st) :: !topDefs;
                           items := TopDef (lhs, st, rhs, curTbl) :: !items
                         end
                     | NONE => fail (fsp, "define: malformed syntax"))
                | SOME {kind = BindCore "define-values", ...} =>
                    (case Stx.syntaxList argsS of
                       SOME [formals, rhs] =>
                         let
                           val (req, tail) = Stx.syntaxImproperList formals
                           val allIds =
                             if Stx.isNull tail then req
                             else if Stx.isIdentifier tail then req @ [tail]
                             else fail (Stx.syntaxSourceSpan tail, "define-values: invalid rest parameter")
                           val idStamps =
                             List.map (fn id =>
                               if Stx.isIdentifier id then (stripUseSites id, freshStamp ctx)
                               else fail (Stx.syntaxSourceSpan id, "define-values: expected identifier")) allIds
                           val ar = if Stx.isNull tail then C.Fixed (List.length req) else C.AtLeast (List.length req)
                           fun addAll t0 =
                             List.foldl (fn ((id, st), t) =>
                               let val nm = Option.valOf (Stx.identName id) in
                                 tableInsert (t, nm, 0, Option.valOf (Stx.identScopes id),
                                   {id = freshBindId ctx, kind = BindLex (st, nm), imported = false})
                               end) t0 idStamps
                         in
                           localTblRef := addAll (!localTblRef);
                           if localTblRef <> tblRef then tblRef := addAll (!tblRef) else ();
                           topDefs := List.rev idStamps @ !topDefs;
                           items := TopMultiDef (ar, idStamps, rhs, curTbl) :: !items
                         end
                     | _ => fail (fsp, "define-values: expected formals and expression"))
                | SOME {kind = BindCore "define-syntax", ...} =>
                    (case Stx.syntaxList argsS of
                       SOME [id, rhs] =>
                         if not (Stx.isIdentifier id) then
                           fail (Stx.syntaxSourceSpan id, "define-syntax: expected identifier")
                         else
                           let
                             val idClean = stripUseSites id
                             val mid = evalTopSyntax (rhs, curTbl)
                             val nm = Option.valOf (Stx.identName idClean)
                             val scs = Option.valOf (Stx.identScopes idClean)
                             val b : binding = {id = freshBindId ctx, kind = BindMacro mid, imported = false}
                           in
                             localTblRef := tableInsert (!localTblRef, nm, 0, scs, b);
                             if localTblRef <> tblRef then
                               tblRef := tableInsert (!tblRef, nm, 0, scs, b)
                             else ()
                           end
                     | _ => fail (fsp, "define-syntax: expected identifier and transformer"))
                | SOME {kind = BindCore "let-syntax", ...} =>
                    (case Stx.syntaxList argsS of
                       SOME (bindsS :: subs) =>
                         let
                           val pairs =
                             case Stx.syntaxList bindsS of
                               SOME ps =>
                                 List.map (fn p =>
                                   case Stx.syntaxList p of
                                     SOME [id, rhs] =>
                                       if Stx.isIdentifier id then (id, rhs)
                                       else fail (Stx.syntaxSourceSpan id, "let-syntax: expected identifier")
                                   | _ => fail (Stx.syntaxSourceSpan p, "let-syntax: invalid binding")) ps
                             | NONE => fail (Stx.syntaxSourceSpan bindsS, "let-syntax: expected binding list")
                           val scLs = freshScope ctx
                           val () = useSiteScopes := scLs :: !useSiteScopes
                           val compiled = List.map (fn (id, rhs) => (Stx.addScope (id, scLs), evalTopSyntax (rhs, curTbl))) pairs
                           val innerTbl =
                             List.foldl (fn ((id, mid), t) =>
                               tableInsert (t, Option.valOf (Stx.identName id), 0,
                                 Option.valOf (Stx.identScopes id),
                                 {id = freshBindId ctx, kind = BindMacro mid, imported = false}))
                               curTbl compiled
                           val innerRef = ref innerTbl
                         in
                           List.app (fn sub => pass1 (Stx.addScope (sub, scLs), innerRef)) subs
                         end
                     | _ => fail (fsp, "let-syntax: malformed syntax"))
                | SOME {kind = BindCore "letrec-syntax", ...} =>
                    (case Stx.syntaxList argsS of
                       SOME (bindsS :: subs) =>
                         let
                           val pairs =
                             case Stx.syntaxList bindsS of
                               SOME ps =>
                                 List.map (fn p =>
                                   case Stx.syntaxList p of
                                     SOME [id, rhs] =>
                                       if Stx.isIdentifier id then (id, rhs)
                                       else fail (Stx.syntaxSourceSpan id, "letrec-syntax: expected identifier")
                                   | _ => fail (Stx.syntaxSourceSpan p, "letrec-syntax: invalid binding")) ps
                             | NONE => fail (Stx.syntaxSourceSpan bindsS, "letrec-syntax: expected binding list")
                           val scLs = freshScope ctx
                           val () = useSiteScopes := scLs :: !useSiteScopes
                           val pre = List.map (fn (id, rhs) =>
                             let
                               val mid = DynArray.length (#macros ctx)
                               val () = DynArray.push (#macros ctx, MacroEntry {
                                 id = mid, isVarTrans = false, proc = I.VVoid,
                                 program = {globals = [], init = C.Lit C.CVoid}, scopesUsed = []
                               })
                             in
                               (Stx.addScope (id, scLs), rhs, mid)
                             end) pairs
                           val innerTbl =
                             List.foldl (fn ((id, _, mid), t) =>
                               tableInsert (t, Option.valOf (Stx.identName id), 0,
                                 Option.valOf (Stx.identScopes id),
                                 {id = freshBindId ctx, kind = BindMacro mid, imported = false}))
                               curTbl pre
                           val () =
                             List.app (fn (_, rhs, mid) =>
                               let
                                 val midNew = evalTopSyntax (Stx.addScope (rhs, scLs), innerTbl)
                                 val entry = DynArray.sub (#macros ctx, midNew)
                               in
                                 DynArray.update (#macros ctx, mid, entry)
                               end) pre
                           val innerRef = ref innerTbl
                         in
                           List.app (fn sub => pass1 (Stx.addScope (sub, scLs), innerRef)) subs
                         end
                     | _ => fail (fsp, "letrec-syntax: malformed syntax"))
                | _ => items := TopExpr (f, curTbl) :: !items
              else items := TopExpr (f, curTbl) :: !items
          | NONE => items := TopExpr (f, curTbl) :: !items
        end

      val () = List.app (fn f => pass1 (f, tblRef)) forms
      val revItems = List.rev (!items)
      val allTopDefs = List.rev (!topDefs)

      (* Bind all top-level definitions into a table for mutual/forward recursion *)
      fun bindTopDefs (t0 : table) : table =
        List.foldl (fn ((id, st), t) =>
          let val nm = Option.valOf (Stx.identName id) in
            tableInsert (t, nm, 0, Option.valOf (Stx.identScopes id),
              {id = freshBindId ctx, kind = BindLex (st, nm), imported = false})
          end) t0 allTopDefs

      val finalTbl = bindTopDefs (!tblRef)

      (* Emit top-level expressions/definitions as a `LetrecStar` when defs exist *)
      val steps : C.core_exp list =
        List.map (fn item =>
          case item of
            TopDef (lhs, st, rhs, t) =>
              let val rhsExp = expandExpr (ctx, bindTopDefs t, 0, rhs) in
                C.SetVar (st, rhsExp)
              end
          | TopMultiDef (ar, idStamps, rhs, t) =>
              let
                val rhsExp = expandExpr (ctx, bindTopDefs t, 0, rhs)
                val tmpParams = List.map (fn _ => freshStamp ctx) idStamps
                val sets = ListPair.map (fn ((_, st), p) => C.SetVar (st, C.Var p)) (idStamps, tmpParams)
              in
                C.CallWithValues (
                  C.Lam {id = freshLamId ctx, name = NONE, span = C.noSpan, clauses = [(C.Fixed 0, [], rhsExp)]},
                  C.Lam {id = freshLamId ctx, name = NONE, span = C.noSpan,
                         clauses = [(ar, tmpParams, C.Begin (sets @ [C.Lit C.CVoid]))]},
                  C.noSpan)
              end
          | TopExpr (e, t) =>
              expandExpr (ctx, bindTopDefs t, 0, e)
        ) revItems

      val seqExp =
        case steps of
          [] => C.Lit C.CVoid
        | [e] => e
        | es => C.Begin es

      val initExp =
        if null allTopDefs then seqExp
        else
          let
            val slots = List.map (fn (_, st) => (st, C.PrimOp ("$uninit", [], C.noSpan))) allTopDefs
            val dummySet = List.filter (fn (id, _) => let val _ = id in true end) allTopDefs
            val _ = dummySet
            (* Note: in ScmCoreLint Raw, `SetVar` inside `LetrecStar` is valid; if we want pure
               `LetrecStar` with `SetVar` or direct `LetrecStar` bindings when rhs doesn't interleave
               side-effecting TopExprs: wait - `SetVar` inside `Let` with `$uninit` or `LetrecStar`:
               Let's check `ScmCoreLint`! `Let (slots, seqExp)` where each slot is `$uninit` and `TopDef`
               does `SetVar (st, rhs)` is 100% valid `Raw` AND `PostLetrec` (after `ScmAssignConv`!) AND
               preserves exact left-to-right interleaved evaluation order in `ScmInterp`!! *)
          in
            (* If all items are `TopDef` followed by trailing `TopExpr`, we can even emit clean `LetrecStar`! *)
            let
              val hasInterleavedExprBeforeDef =
                let
                  fun check ([], _) = false
                    | check (TopExpr _ :: rest, _) = check (rest, true)
                    | check (TopDef _ :: _, true) = true
                    | check (TopMultiDef _ :: _, true) = true
                    | check (_ :: rest, seenE) = check (rest, seenE)
                in
                  check (revItems, false)
                end
            in
              if not hasInterleavedExprBeforeDef andalso List.all (fn TopMultiDef _ => false | _ => true) revItems then
                let
                  val recBinds =
                    List.mapPartial (fn TopDef (_, st, rhs, t) =>
                      SOME (st, expandExpr (ctx, bindTopDefs t, 0, rhs))
                    | _ => NONE) revItems
                  val exprSeq =
                    case List.mapPartial (fn TopExpr (e, t) => SOME (expandExpr (ctx, bindTopDefs t, 0, e)) | _ => NONE) revItems of
                      [] => C.Lit C.CVoid
                    | [x] => x
                    | xs => C.Begin xs
                in
                  C.LetrecStar (recBinds, exprSeq)
                end
              else
                C.Let (slots, seqExp)
            end
          end

      val prog : C.program = {
        globals = collectReferencedGlobals initExp,
        init = initExp
      }
      val env' : env = {ctx = ctx, table = finalTbl, maxImpScope = maxImpScope}
      val exps = exportBindings (env', [])
    in
      {
        program = prog,
        exports = exps,
        env = env',
        maxStamp = C.maxStampProg prog,
        maxLamId = C.maxLamIdProg prog
      }
    end

  fun expandOne (e : env, form : Stx.stx) : C.core_exp * env =
    let
      val res = expand (e, [form])
    in
      (#init (#program res), #env res)
    end

  fun expandDatum (cfg : D.config, spannedList : Da.spanned list) : expand_result =
    expand (initialEnv cfg, List.map Stx.fromSpanned spannedList)

  fun expandSource (cfg : D.config, file : string, src : string) : expand_result =
    expandDatum (cfg, ScmReader.readSpanned (cfg, file, src))
end
