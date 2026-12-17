(* James Clark's hash-consed memoized Brzozowski derivative validator for
   ISO/IEC 19757-2 RELAX NG with O(depth) single-pass streaming, comment/PI-
   transparent character coalescing, zero-buffer <text/> fast path, DTD
   Compatibility ID/IDREF checking, and expected-set multi-error recovery
   (docs/plans/lib/relaxng.md, M4). *)
structure RngDeriv =
struct
  structure A = RngAst
  structure NC = RngNameClass
  structure DT = RngDatatype
  structure S = RngSimplify
  structure DC = RngDtdCompat

  type validation_error = {
    code : string,
    message : string,
    expected : string list,
    span : XmlPos.span option,
    path : string
  }

  type validation_result = {
    valid : bool,
    errors : validation_error list,
    warnings : validation_error list,
    augmented : Xml.document option
  }

  (* ---- Hash-Consed Pattern Nodes ---- *)

  val idNotAllowed : int = 0
  val idEmpty : int = 1
  val idText : int = 2

  datatype pnode =
      PNotAllowed
    | PEmpty
    | PText
    | PElemRef of int
    | PAttr of {nc : NC.name_class, body : int}
    | PData of {
        lib : DT.library,
        typeName : string,
        params : (string * string) list,
        except : int option
      }
    | PValue of {
        lib : DT.library,
        typeName : string,
        value : string,
        schemaCtx : DT.context
      }
    | PList of int
    | PChoice of int * int
    | PGroup of int * int
    | PInterleave of int * int
    | POneOrMore of int
    | PAfter of int * int

  type compiled_elem = {
    id : int,
    name : string,
    nc : NC.name_class,
    bodyPat : int
  }

  (* Immutable compiled schema ready for concurrent/repeated validation. *)
  type compiled_schema = {
    config : RngConfig.config,
    simpleGrammar : S.simple_grammar,
    compat : DC.compat_info,
    startPat : int,
    elems : compiled_elem vector,
    baseNodes : pnode vector,
    baseNullable : bool vector,
    baseNeedsTextBuf : bool vector,
    baseHasAttr : bool vector
  }

  (* Hash table keyed by (tag, a, b) packed into a 3-int key for O(1) hash-consing. *)
  structure TriKey =
  struct
    type hash_key = int * int * int
    fun hash (t, a, b) =
      let
        val w = Word32.xorb (Word32.fromInt t * 0wx9E3779B1,
                  Word32.xorb (Word32.fromInt a * 0wx85EBCA77, Word32.fromInt b * 0wxC2B2AE3D))
      in
        Word32.xorb (w, Word32.>> (w, 0w16))
      end
    fun same ((t1, a1, b1), (t2, a2, b2)) = t1 = t2 andalso a1 = a2 andalso b1 = b2
  end

  structure TriTable = HashTableFn (TriKey)

  structure PairKey =
  struct
    type hash_key = int * int
    fun hash (a, b) =
      let val w = Word32.xorb (Word32.fromInt a * 0wx9E3779B1, Word32.fromInt b * 0wx85EBCA77)
      in Word32.xorb (w, Word32.>> (w, 0w16)) end
    fun same ((a1, b1), (a2, b2)) = a1 = a2 andalso b1 = b2
  end

  structure PairTable = HashTableFn (PairKey)

  (* ---- Mutable Pattern Arena (used both during compile and as overlay per validation run) ---- *)

  type arena = {
    nodes : pnode DynArray.t,
    nullable : bool DynArray.t,
    needsTextBuf : bool DynArray.t,
    hasAttr : bool DynArray.t,
    intern : int TriTable.table,
    maxNodes : int,
    limitHit : bool ref
  }

  fun newArena (maxNodes : int) : arena =
    let
      val nodes = DynArray.new (64, PNotAllowed)
      val nullable = DynArray.new (64, false)
      val needsTextBuf = DynArray.new (64, false)
      val hasAttr = DynArray.new (64, false)
      val () = DynArray.push (nodes, PNotAllowed)
      val () = DynArray.push (nullable, false)
      val () = DynArray.push (needsTextBuf, false)
      val () = DynArray.push (hasAttr, false)
      val () = DynArray.push (nodes, PEmpty)
      val () = DynArray.push (nullable, true)
      val () = DynArray.push (needsTextBuf, false)
      val () = DynArray.push (hasAttr, false)
      val () = DynArray.push (nodes, PText)
      val () = DynArray.push (nullable, true)
      val () = DynArray.push (needsTextBuf, false)
      val () = DynArray.push (hasAttr, false)
    in
      {
        nodes = nodes,
        nullable = nullable,
        needsTextBuf = needsTextBuf,
        hasAttr = hasAttr,
        intern = TriTable.create 256,
        maxNodes = maxNodes,
        limitHit = ref false
      }
    end

  fun cloneArenaFromSchema (cs : compiled_schema) : arena =
    let
      val n = Vector.length (#baseNodes cs)
      val cap = Int.max (64, n + 64)
      val nodes = DynArray.new (cap, PNotAllowed)
      val nullable = DynArray.new (cap, false)
      val needsTextBuf = DynArray.new (cap, false)
      val hasAttr = DynArray.new (cap, false)
      val intern = TriTable.create (Int.max (256, n * 2))
      fun copy i =
        if i >= n then ()
        else
          let
            val nd = Vector.sub (#baseNodes cs, i)
            val () = DynArray.push (nodes, nd)
            val () = DynArray.push (nullable, Vector.sub (#baseNullable cs, i))
            val () = DynArray.push (needsTextBuf, Vector.sub (#baseNeedsTextBuf cs, i))
            val () = DynArray.push (hasAttr, Vector.sub (#baseHasAttr cs, i))
            val () =
              case nd of
                PElemRef eid => TriTable.insert (intern, (1, eid, 0), i)
              | PChoice (a, b) => TriTable.insert (intern, (2, a, b), i)
              | PGroup (a, b) => TriTable.insert (intern, (3, a, b), i)
              | PInterleave (a, b) => TriTable.insert (intern, (4, a, b), i)
              | POneOrMore a => TriTable.insert (intern, (5, a, 0), i)
              | PList a => TriTable.insert (intern, (6, a, 0), i)
              | PAfter (a, b) => TriTable.insert (intern, (7, a, b), i)
              | _ => ()
          in
            copy (i + 1)
          end
      val () = copy 0
    in
      {
        nodes = nodes,
        nullable = nullable,
        needsTextBuf = needsTextBuf,
        hasAttr = hasAttr,
        intern = intern,
        maxNodes = #maxPatternNodes (RngConfig.limitsOf (#config cs)),
        limitHit = ref false
      }
    end

  fun nodeOf (ar : arena, id : int) : pnode = DynArray.sub (#nodes ar, id)
  fun isNullable (ar : arena, id : int) : bool = DynArray.sub (#nullable ar, id)
  fun needsTextBuf (ar : arena, id : int) : bool = DynArray.sub (#needsTextBuf ar, id)
  fun hasAttr (ar : arena, id : int) : bool = DynArray.sub (#hasAttr ar, id)

  fun allocNode (ar : arena, nd : pnode, nul : bool, ntb : bool, ha : bool) : int =
    let
      val id = DynArray.length (#nodes ar)
    in
      if id >= #maxNodes ar then
        (#limitHit ar := true; idNotAllowed)
      else
        (DynArray.push (#nodes ar, nd);
         DynArray.push (#nullable ar, nul);
         DynArray.push (#needsTextBuf ar, ntb);
         DynArray.push (#hasAttr ar, ha);
         id)
    end

  fun internKey (ar : arena, key : int * int * int, nd : pnode, nul : bool, ntb : bool, ha : bool) : int =
    case TriTable.find (#intern ar, key) of
      SOME id => id
    | NONE =>
        let val id = allocNode (ar, nd, nul, ntb, ha)
        in
          if not (! (#limitHit ar)) then TriTable.insert (#intern ar, key, id) else ();
          id
        end

  (* ---- Algebraic Smart Constructors ---- *)

  fun mkElemRef (ar : arena, eid : int) : int =
    internKey (ar, (1, eid, 0), PElemRef eid, false, false, false)

  fun mkChoice (ar : arena, a : int, b : int) : int =
    if a = idNotAllowed then b
    else if b = idNotAllowed then a
    else if a = b then a
    else
      let
        val (x, y) = if a < b then (a, b) else (b, a)
        (* Dedup immediate nested choice x | (x | z) => x | z *)
        val redundant =
          case nodeOf (ar, y) of
            PChoice (y1, y2) => x = y1 orelse x = y2
          | _ => false
      in
        if redundant then y
        else
          internKey (ar, (2, x, y), PChoice (x, y),
            isNullable (ar, x) orelse isNullable (ar, y),
            needsTextBuf (ar, x) orelse needsTextBuf (ar, y),
            hasAttr (ar, x) orelse hasAttr (ar, y))
      end

  fun mkGroup (ar : arena, a : int, b : int) : int =
    if a = idNotAllowed orelse b = idNotAllowed then idNotAllowed
    else if a = idEmpty then b
    else if b = idEmpty then a
    else
      internKey (ar, (3, a, b), PGroup (a, b),
        isNullable (ar, a) andalso isNullable (ar, b),
        needsTextBuf (ar, a) orelse needsTextBuf (ar, b),
        hasAttr (ar, a) orelse hasAttr (ar, b))

  fun mkInterleave (ar : arena, a : int, b : int) : int =
    if a = idNotAllowed orelse b = idNotAllowed then idNotAllowed
    else if a = idEmpty then b
    else if b = idEmpty then a
    else
      let val (x, y) = if a <= b then (a, b) else (b, a)
      in
        internKey (ar, (4, x, y), PInterleave (x, y),
          isNullable (ar, x) andalso isNullable (ar, y),
          needsTextBuf (ar, x) orelse needsTextBuf (ar, y),
          hasAttr (ar, x) orelse hasAttr (ar, y))
      end

  fun mkOneOrMore (ar : arena, a : int) : int =
    if a = idNotAllowed then idNotAllowed
    else if a = idEmpty then idEmpty
    else if a = idText then idText
    else
      internKey (ar, (5, a, 0), POneOrMore a,
        isNullable (ar, a), needsTextBuf (ar, a), hasAttr (ar, a))

  fun mkList (ar : arena, a : int) : int =
    if a = idNotAllowed then idNotAllowed
    else internKey (ar, (6, a, 0), PList a, false, true, false)

  fun mkAfter (ar : arena, a : int, b : int) : int =
    if a = idNotAllowed orelse b = idNotAllowed then idNotAllowed
    else
      internKey (ar, (7, a, b), PAfter (a, b),
        false, needsTextBuf (ar, a), hasAttr (ar, a))

  (* ---- Compile Simple Grammar into Hash-Consed Compiled Schema ---- *)

  fun compile (cfg : RngConfig.config, sg : S.simple_grammar, compat : DC.compat_info) : compiled_schema =
    let
      val dtReg = RngConfig.datatypeRegistryOf cfg
      val ar = newArena (#maxPatternNodes (RngConfig.limitsOf cfg))
      val cache = IntTable.create 256 : int IntTable.table

      fun lower (p : S.simple_pat) : int =
        let val sid = S.spId p
        in
          case IntTable.find (cache, sid) of
            SOME pid => pid
          | NONE =>
              let
                val pid =
                  case S.spNode p of
                    S.SEmpty => idEmpty
                  | S.SNotAllowed => idNotAllowed
                  | S.SText => idText
                  | S.SRef eid => mkElemRef (ar, eid)
                  | S.SAttribute {nc, body, ...} =>
                      let val b = lower body
                      in allocNode (ar, PAttr {nc = nc, body = b}, false, false, true) end
                  | S.SGroup (a, b) => mkGroup (ar, lower a, lower b)
                  | S.SInterleave (a, b) => mkInterleave (ar, lower a, lower b)
                  | S.SChoice (a, b) => mkChoice (ar, lower a, lower b)
                  | S.SOneOrMore a => mkOneOrMore (ar, lower a)
                  | S.SList a => mkList (ar, lower a)
                  | S.SData {libUri, typeName, params, except, ...} =>
                      let
                        val lib = valOf (DT.find (dtReg, libUri))
                        val exc = Option.map lower except
                      in
                        allocNode (ar, PData {lib = lib, typeName = typeName, params = params, except = exc},
                          false, true, false)
                      end
                  | S.SValue {libUri, typeName, value, inScopeNs, ...} =>
                      let
                        val lib = valOf (DT.find (dtReg, libUri))
                        val schemaCtx : DT.context = {namespaces = inScopeNs, unparsedEntities = [], notations = []}
                      in
                        allocNode (ar, PValue {lib = lib, typeName = typeName, value = value, schemaCtx = schemaCtx},
                          false, true, false)
                      end
                val () = IntTable.insert (cache, sid, pid)
              in
                pid
              end
        end

      val startPat = lower (#start sg)
      val elems =
        Vector.map (fn ed =>
          {id = #id ed, name = #name ed, nc = #nc ed, bodyPat = lower (#body ed)}) (#defs sg)
      val n = DynArray.length (#nodes ar)
    in
      {
        config = cfg,
        simpleGrammar = sg,
        compat = compat,
        startPat = startPat,
        elems = elems,
        baseNodes = Vector.tabulate (n, fn i => DynArray.sub (#nodes ar, i)),
        baseNullable = Vector.tabulate (n, fn i => DynArray.sub (#nullable ar, i)),
        baseNeedsTextBuf = Vector.tabulate (n, fn i => DynArray.sub (#needsTextBuf ar, i)),
        baseHasAttr = Vector.tabulate (n, fn i => DynArray.sub (#hasAttr ar, i))
      }
    end

  (* ---- Runtime Validation Session (Memoized Derivatives + ID/IDREF + Diagnostics) ---- *)

  fun isXmlSpace (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"

  fun isXmlWhitespace (s : string) : bool =
    let
      val n = size s
      fun loop i = i >= n orelse (isXmlSpace (String.sub (s, i)) andalso loop (i + 1))
    in
      loop 0
    end

  type session = {
    schema : compiled_schema,
    ar : arena,
    maxMemo : int,
    maxListTokens : int,
    maxTextBytes : int,
    maxIdEntries : int,
    maxErrors : int,
    qnameIntern : int StringTable.table,
    nextQId : int ref,
    startTagMemo : int PairTable.table ref,
    startTagMemoCount : int ref,
    closeTagMemo : int IntTable.table ref,
    closeTagMemoCount : int ref,
    endTagMemo : int IntTable.table ref,
    endTagMemoCount : int ref,
    errorsRev : validation_error list ref,
    errorCount : int ref,
    (* DTD Compatibility ID/IDREF tables *)
    declaredIds : (XmlPos.span option * string) StringTable.table,
    declaredIdCount : int ref,
    referencedIdsRev : (string * XmlPos.span option * string) list ref,
    unparsedEntities : string list ref,
    notations : string list ref
  }

  fun newSession (cs : compiled_schema) : session =
    let val lim = RngConfig.limitsOf (#config cs)
    in
      {
        schema = cs,
        ar = cloneArenaFromSchema cs,
        maxMemo = #maxMemoEntries lim,
        maxListTokens = #maxListTokens lim,
        maxTextBytes = #maxTextBytes lim,
        maxIdEntries = #maxIdEntries lim,
        maxErrors = #maxErrors lim,
        qnameIntern = StringTable.create 64,
        nextQId = ref 0,
        startTagMemo = ref (PairTable.create 256),
        startTagMemoCount = ref 0,
        closeTagMemo = ref (IntTable.create 256),
        closeTagMemoCount = ref 0,
        endTagMemo = ref (IntTable.create 256),
        endTagMemoCount = ref 0,
        errorsRev = ref [],
        errorCount = ref 0,
        declaredIds = StringTable.create 64,
        declaredIdCount = ref 0,
        referencedIdsRev = ref [],
        unparsedEntities = ref [],
        notations = ref []
      }
    end

  fun addError (st : session, err : validation_error) : unit =
    if ! (#errorCount st) >= #maxErrors st then ()
    else
      (#errorCount st := ! (#errorCount st) + 1;
       #errorsRev st := err :: ! (#errorsRev st))

  fun internQName (st : session, uri : string, loc : string) : int =
    let val key = uri ^ "\000" ^ loc
    in
      case StringTable.find (#qnameIntern st, key) of
        SOME qid => qid
      | NONE =>
          let val qid = ! (#nextQId st)
          in
            #nextQId st := qid + 1;
            StringTable.insert (#qnameIntern st, key, qid);
            qid
          end
    end

  (* ---- Expected-Set Collector for Rich Error Diagnostics ---- *)

  fun collectExpected (st : session, p : int) : string list =
    let
      val ar = #ar st
      val elems = #elems (#schema st)
      val seen = IntTable.create 32 : unit IntTable.table
      val acc = ref StringSet.empty
      fun add s = acc := StringSet.add (!acc, s)
      fun walk (id : int) : unit =
        if isSome (IntTable.find (seen, id)) orelse StringSet.numItems (!acc) >= 12 then ()
        else
          (IntTable.insert (seen, id, ());
           case nodeOf (ar, id) of
             PNotAllowed => ()
           | PEmpty => ()
           | PText => add "text"
           | PElemRef eid => add ("element " ^ NC.format (#nc (Vector.sub (elems, eid))))
           | PAttr {nc, ...} => add ("attribute " ^ NC.format nc)
           | PData {typeName, ...} => add ("datatype " ^ typeName)
           | PValue {value, ...} => add ("\"" ^ value ^ "\"")
           | PList _ => add "list"
           | PChoice (a, b) => (walk a; walk b)
           | PGroup (a, b) => (walk a; if isNullable (ar, a) then walk b else ())
           | PInterleave (a, b) => (walk a; walk b)
           | POneOrMore a => walk a
           | PAfter (h, _) => walk h)
      val () = walk p
    in
      StringSet.toList (!acc)
    end

  (* ---- Core Clark Derivatives ---- *)

  fun applyAfter (ar : arena, f : int -> int, p : int) : int =
    case nodeOf (ar, p) of
      PAfter (h, t) => mkAfter (ar, h, f t)
    | PChoice (a, b) => mkChoice (ar, applyAfter (ar, f, a), applyAfter (ar, f, b))
    | _ => idNotAllowed

  fun startTagOpenDeriv (st : session, p : int, q as {uri, localName} : {uri : string, localName : string}, qid : int) : int =
    let val ar = #ar st
    in
      case nodeOf (ar, p) of
        PAfter (h, t) =>
          let val dh = startTagOpenDeriv (st, h, q, qid)
          in applyAfter (ar, fn hRest => mkAfter (ar, hRest, t), dh) end
      | PNotAllowed => idNotAllowed
      | PEmpty => idNotAllowed
      | PText => idNotAllowed
      | PData _ => idNotAllowed
      | PValue _ => idNotAllowed
      | PList _ => idNotAllowed
      | PAttr _ => idNotAllowed
      | _ =>
          let val key = (p, qid)
          in
            case PairTable.find (! (#startTagMemo st), key) of
              SOME res => res
            | NONE =>
                let
                  val res =
                    case nodeOf (ar, p) of
                      PElemRef eid =>
                        let val ed = Vector.sub (#elems (#schema st), eid)
                        in
                          if NC.contains (#nc ed, q) then mkAfter (ar, #bodyPat ed, idEmpty)
                          else idNotAllowed
                        end
                    | PChoice (a, b) =>
                        mkChoice (ar, startTagOpenDeriv (st, a, q, qid), startTagOpenDeriv (st, b, q, qid))
                    | PGroup (a, b) =>
                        let val d1 = applyAfter (ar, fn t => mkGroup (ar, t, b), startTagOpenDeriv (st, a, q, qid))
                        in
                          if isNullable (ar, a) then mkChoice (ar, d1, startTagOpenDeriv (st, b, q, qid))
                          else d1
                        end
                    | PInterleave (a, b) =>
                        mkChoice (ar,
                          applyAfter (ar, fn t => mkInterleave (ar, t, b), startTagOpenDeriv (st, a, q, qid)),
                          applyAfter (ar, fn t => mkInterleave (ar, a, t), startTagOpenDeriv (st, b, q, qid)))
                    | POneOrMore a =>
                        applyAfter (ar, fn t => mkGroup (ar, t, mkChoice (ar, p, idEmpty)), startTagOpenDeriv (st, a, q, qid))
                    | _ => idNotAllowed
                  val () =
                    if ! (#startTagMemoCount st) >= #maxMemo st then
                      (#startTagMemo st := PairTable.create 256; #startTagMemoCount st := 0)
                    else ()
                  val () =
                    if not (! (#limitHit ar)) then
                      (PairTable.insert (! (#startTagMemo st), key, res);
                       #startTagMemoCount st := ! (#startTagMemoCount st) + 1)
                    else ()
                in
                  res
                end
          end
    end

  fun splitListTokens (s : string, maxToks : int) : string list option =
    let
      val n = size s
      fun loop (i, cnt, acc) =
        if i >= n then SOME (List.rev acc)
        else if isXmlSpace (String.sub (s, i)) then loop (i + 1, cnt, acc)
        else if cnt >= maxToks then NONE
        else
          let
            fun toEnd j = if j < n andalso not (isXmlSpace (String.sub (s, j))) then toEnd (j + 1) else j
            val j = toEnd (i + 1)
          in
            loop (j, cnt + 1, String.substring (s, i, j - i) :: acc)
          end
    in
      loop (0, 0, [])
    end

  fun textOnlyDeriv (st : session, ctx : DT.context, p : int, s : string, sp : XmlPos.span option, path : string) : int =
    let val ar = #ar st
    in
      case nodeOf (ar, p) of
        PAfter (h, t) => mkAfter (ar, textOnlyDeriv (st, ctx, h, s, sp, path), t)
      | PText => idText
      | PChoice (a, b) =>
          mkChoice (ar, textOnlyDeriv (st, ctx, a, s, sp, path), textOnlyDeriv (st, ctx, b, s, sp, path))
      | PGroup (a, b) =>
          let val d1 = mkGroup (ar, textOnlyDeriv (st, ctx, a, s, sp, path), b)
          in
            if isNullable (ar, a) then mkChoice (ar, d1, textOnlyDeriv (st, ctx, b, s, sp, path))
            else d1
          end
      | PInterleave (a, b) =>
          mkChoice (ar,
            mkInterleave (ar, textOnlyDeriv (st, ctx, a, s, sp, path), b),
            mkInterleave (ar, a, textOnlyDeriv (st, ctx, b, s, sp, path)))
      | POneOrMore a =>
          mkGroup (ar, textOnlyDeriv (st, ctx, a, s, sp, path), mkChoice (ar, p, idEmpty))
      | PData {lib, typeName, params, except} =>
          (case #validate lib {typeName = typeName, params = params, context = ctx} s of
             Xsd.Err _ => idNotAllowed
           | Xsd.Ok () =>
               (case except of
                  NONE => idEmpty
                | SOME ep =>
                    if isNullable (ar, textOnlyDeriv (st, ctx, ep, s, sp, path)) then idNotAllowed
                    else idEmpty))
      | PValue {lib, typeName, value, schemaCtx} =>
          if #valueEqual lib {typeName = typeName, context1 = schemaCtx, value1 = value, context2 = ctx, value2 = s} then
            idEmpty
          else idNotAllowed
      | PList inner =>
          (case splitListTokens (s, #maxListTokens st) of
             NONE =>
               (addError (st, {
                  code = "RNG-LIMIT-LIST",
                  message = "List token count exceeded maxListTokens (" ^ Int.toString (#maxListTokens st) ^ ")",
                  expected = [],
                  span = sp,
                  path = path
                });
                idNotAllowed)
           | SOME toks =>
               let
                 fun step (lp, []) = lp
                   | step (lp, tok :: rest) =
                       if lp = idNotAllowed then idNotAllowed
                       else step (textOnlyDeriv (st, ctx, lp, tok, sp, path), rest)
               in
                 if isNullable (ar, step (inner, toks)) then idEmpty else idNotAllowed
               end)
      | _ => idNotAllowed
    end

  fun valueMatch (st : session, ctx : DT.context, p : int, v : string, sp : XmlPos.span option, path : string) : bool =
    let val ar = #ar st
    in
      (isNullable (ar, p) andalso isXmlWhitespace v)
      orelse isNullable (ar, textOnlyDeriv (st, ctx, p, v, sp, path))
    end

  fun attDeriv (st : session, ctx : DT.context, p : int, q : {uri : string, localName : string}, v : string,
                sp : XmlPos.span option, path : string) : int =
    let val ar = #ar st
    in
      if not (hasAttr (ar, p)) then idNotAllowed
      else
        case nodeOf (ar, p) of
          PAfter (h, t) => mkAfter (ar, attDeriv (st, ctx, h, q, v, sp, path), t)
        | PAttr {nc, body} =>
            if NC.contains (nc, q) andalso valueMatch (st, ctx, body, v, sp, path) then idEmpty
            else idNotAllowed
        | PChoice (a, b) =>
            mkChoice (ar, attDeriv (st, ctx, a, q, v, sp, path), attDeriv (st, ctx, b, q, v, sp, path))
        | PGroup (a, b) =>
            mkChoice (ar,
              mkGroup (ar, attDeriv (st, ctx, a, q, v, sp, path), b),
              mkGroup (ar, a, attDeriv (st, ctx, b, q, v, sp, path)))
        | PInterleave (a, b) =>
            mkChoice (ar,
              mkInterleave (ar, attDeriv (st, ctx, a, q, v, sp, path), b),
              mkInterleave (ar, a, attDeriv (st, ctx, b, q, v, sp, path)))
        | POneOrMore a =>
            mkGroup (ar, attDeriv (st, ctx, a, q, v, sp, path), mkChoice (ar, p, idEmpty))
        | _ => idNotAllowed
    end

  fun attRecoverNameDeriv (st : session, p : int, q : {uri : string, localName : string}) : int =
    let val ar = #ar st
    in
      if not (hasAttr (ar, p)) then idNotAllowed
      else
        case nodeOf (ar, p) of
          PAfter (h, t) => mkAfter (ar, attRecoverNameDeriv (st, h, q), t)
        | PAttr {nc, ...} => if NC.contains (nc, q) then idEmpty else idNotAllowed
        | PChoice (a, b) => mkChoice (ar, attRecoverNameDeriv (st, a, q), attRecoverNameDeriv (st, b, q))
        | PGroup (a, b) =>
            mkChoice (ar,
              mkGroup (ar, attRecoverNameDeriv (st, a, q), b),
              mkGroup (ar, a, attRecoverNameDeriv (st, b, q)))
        | PInterleave (a, b) =>
            mkChoice (ar,
              mkInterleave (ar, attRecoverNameDeriv (st, a, q), b),
              mkInterleave (ar, a, attRecoverNameDeriv (st, b, q)))
        | POneOrMore a => mkGroup (ar, attRecoverNameDeriv (st, a, q), mkChoice (ar, p, idEmpty))
        | _ => idNotAllowed
    end

  fun stripAttrsRecover (ar : arena, p : int) : int =
    if not (hasAttr (ar, p)) then p
    else
      case nodeOf (ar, p) of
        PAfter (h, t) => mkAfter (ar, stripAttrsRecover (ar, h), t)
      | PAttr _ => idEmpty
      | PChoice (a, b) => mkChoice (ar, stripAttrsRecover (ar, a), stripAttrsRecover (ar, b))
      | PGroup (a, b) => mkGroup (ar, stripAttrsRecover (ar, a), stripAttrsRecover (ar, b))
      | PInterleave (a, b) => mkInterleave (ar, stripAttrsRecover (ar, a), stripAttrsRecover (ar, b))
      | POneOrMore a => mkOneOrMore (ar, stripAttrsRecover (ar, a))
      | _ => p

  fun startTagCloseDeriv (st : session, p : int) : int =
    let val ar = #ar st
    in
      if not (hasAttr (ar, p)) then p
      else
        case nodeOf (ar, p) of
          PAfter (h, t) => mkAfter (ar, startTagCloseDeriv (st, h), t)
        | _ =>
            (case IntTable.find (! (#closeTagMemo st), p) of
               SOME res => res
             | NONE =>
                 let
                   val res =
                     case nodeOf (ar, p) of
                       PAttr _ => idNotAllowed
                     | PChoice (a, b) => mkChoice (ar, startTagCloseDeriv (st, a), startTagCloseDeriv (st, b))
                     | PGroup (a, b) => mkGroup (ar, startTagCloseDeriv (st, a), startTagCloseDeriv (st, b))
                     | PInterleave (a, b) => mkInterleave (ar, startTagCloseDeriv (st, a), startTagCloseDeriv (st, b))
                     | POneOrMore a => mkOneOrMore (ar, startTagCloseDeriv (st, a))
                     | _ => p
                   val () =
                     if ! (#closeTagMemoCount st) >= #maxMemo st then
                       (#closeTagMemo st := IntTable.create 256; #closeTagMemoCount st := 0)
                     else ()
                   val () =
                     if not (! (#limitHit ar)) then
                       (IntTable.insert (! (#closeTagMemo st), p, res);
                        #closeTagMemoCount st := ! (#closeTagMemoCount st) + 1)
                     else ()
                 in
                   res
                 end)
    end

  fun endTagDeriv (st : session, p : int) : int =
    let val ar = #ar st
    in
      case IntTable.find (! (#endTagMemo st), p) of
        SOME res => res
      | NONE =>
          let
            val res =
              case nodeOf (ar, p) of
                PChoice (a, b) => mkChoice (ar, endTagDeriv (st, a), endTagDeriv (st, b))
              | PAfter (h, t) => if isNullable (ar, h) then t else idNotAllowed
              | _ => idNotAllowed
            val () =
              if ! (#endTagMemoCount st) >= #maxMemo st then
                (#endTagMemo st := IntTable.create 256; #endTagMemoCount st := 0)
              else ()
            val () =
              if not (! (#limitHit ar)) then
                (IntTable.insert (! (#endTagMemo st), p, res);
                 #endTagMemoCount st := ! (#endTagMemoCount st) + 1)
              else ()
          in
            res
          end
    end

  (* Recovery helper when EndElement fails: advance past PAfter regardless of nullability. *)
  fun forceEndTagDeriv (ar : arena, p : int) : int =
    case nodeOf (ar, p) of
      PChoice (a, b) => mkChoice (ar, forceEndTagDeriv (ar, a), forceEndTagDeriv (ar, b))
    | PAfter (_, t) => t
    | _ => idNotAllowed

  (* ---- DTD Compatibility ID/IDREF Recording ---- *)

  fun recordAttrIds (st : session, elemQ : {uri : string, localName : string},
                     attrQ : {uri : string, localName : string}, v : string,
                     sp : XmlPos.span option, path : string) : unit =
    if not (RngConfig.checkIdIdrefOf (#config (#schema st))) then ()
    else
      case DC.idKindFor (#compat (#schema st)) {
             elemUri = #uri elemQ, elemLocal = #localName elemQ,
             attrUri = #uri attrQ, attrLocal = #localName attrQ
           } of
        DT.IdNone => ()
      | DT.IdType =>
          let val norm = DT.normalizeToken v
          in
            if norm = "" then ()
            else
              case StringTable.find (#declaredIds st, norm) of
                SOME _ =>
                  addError (st, {
                    code = "RNG-ID-DUP",
                    message = "Duplicate ID value '" ^ norm ^ "'",
                    expected = [],
                    span = sp,
                    path = path
                  })
              | NONE =>
                  if ! (#declaredIdCount st) >= #maxIdEntries st then
                    addError (st, {
                      code = "RNG-LIMIT-IDS",
                      message = "Declared ID count exceeded maxIdEntries (" ^ Int.toString (#maxIdEntries st) ^ ")",
                      expected = [],
                      span = sp,
                      path = path
                    })
                  else
                    (StringTable.insert (#declaredIds st, norm, (sp, path));
                     #declaredIdCount st := ! (#declaredIdCount st) + 1)
          end
      | DT.IdRefType =>
          let val norm = DT.normalizeToken v
          in
            if norm = "" then ()
            else #referencedIdsRev st := (norm, sp, path) :: ! (#referencedIdsRev st)
          end
      | DT.IdRefsType =>
          let
            val toks = String.tokens isXmlSpace v
          in
            List.app (fn tok =>
              #referencedIdsRev st := (tok, sp, path) :: ! (#referencedIdsRev st)) toks
          end

  fun verifyIdRefs (st : session) : unit =
    if not (RngConfig.checkIdIdrefOf (#config (#schema st))) then ()
    else
      List.app (fn (refId, sp, path) =>
        case StringTable.find (#declaredIds st, refId) of
          SOME _ => ()
        | NONE =>
            addError (st, {
              code = "RNG-IDREF-MISSING",
              message = "IDREF '" ^ refId ^ "' does not match any declared ID in document",
              expected = [],
              span = sp,
              path = path
            })) (List.rev (! (#referencedIdsRev st)))

  (* ---- Shared Event-Driven Streaming Validator (O(depth) Memory!) ---- *)

  fun fmtQ (uri : string, loc : string) : string =
    if uri = "" then loc else "{" ^ uri ^ "}" ^ loc

  type elem_frame = {
    path : string,
    inScopeNs : (string option * string) list,
    hasChildElem : bool,
    hasText : bool,
    nonWsSeen : bool,
    textBuf : CharBuf.t option,
    textBytes : int,
    textOverflow : bool,
    textSpan : XmlPos.span option
  }

  type stream_state = {
    st : session,
    pat : int ref,
    skipDepth : int ref,
    stack : elem_frame list ref
  }

  fun mkStreamState (cs : compiled_schema) : stream_state =
    {
      st = newSession cs,
      pat = ref (#startPat cs),
      skipDepth = ref 0,
      stack = ref []
    }

  fun currentCtx (ss : stream_state) : DT.context =
    let
      val ns =
        case ! (#stack ss) of
          fr :: _ => #inScopeNs fr
        | [] => [(SOME "xml", XmlName.xmlNamespace)]
    in
      {
        namespaces = ns,
        unparsedEntities = ! (#unparsedEntities (#st ss)),
        notations = ! (#notations (#st ss))
      }
    end

  fun currentPath (ss : stream_state) : string =
    case ! (#stack ss) of
      fr :: _ => #path fr
    | [] => "/"

  fun flushTextBeforeChild (ss : stream_state, isEndTag : bool) : unit =
    case ! (#stack ss) of
      [] => ()
    | fr :: rest =>
        let
          val st = #st ss
          val ar = #ar st
          val p0 = ! (#pat ss)
          val ctx = currentCtx ss
          val path = #path fr
          val sp = #textSpan fr
          val () =
            if #textOverflow fr then
              addError (st, {
                code = "RNG-LIMIT-TEXT",
                message = "Character content exceeded maxTextBytes (" ^ Int.toString (#maxTextBytes st) ^ ")",
                expected = [],
                span = sp,
                path = path
              })
            else if isEndTag andalso not (#hasChildElem fr) then
              (* Single text child or empty element (<a/> -> "") *)
              let
                val s =
                  case #textBuf fr of
                    SOME buf => CharBuf.contents buf
                  | NONE => if #nonWsSeen fr then "x" else ""
                val p1 =
                  if isXmlWhitespace s then
                    mkChoice (ar, p0, textOnlyDeriv (st, ctx, p0, s, sp, path))
                  else
                    textOnlyDeriv (st, ctx, p0, s, sp, path)
              in
                if p1 = idNotAllowed andalso p0 <> idNotAllowed then
                  addError (st, {
                    code = "RNG-TEXT-INVALID",
                    message = "Invalid character content '" ^ (if size s > 64 then String.substring (s, 0, 64) ^ "..." else s) ^ "'",
                    expected = collectExpected (st, p0),
                    span = sp,
                    path = path
                  })
                else #pat ss := p1
              end
            else if #hasText fr then
              (* Text before or between child elements *)
              let
                val s =
                  case #textBuf fr of
                    SOME buf => CharBuf.contents buf
                  | NONE => if #nonWsSeen fr then "x" else ""
              in
                if isXmlWhitespace s then ()
                else
                  let val p1 = textOnlyDeriv (st, ctx, p0, s, sp, path)
                  in
                    if p1 = idNotAllowed andalso p0 <> idNotAllowed then
                      addError (st, {
                        code = "RNG-TEXT-INVALID",
                        message = "Unexpected character content",
                        expected = collectExpected (st, p0),
                        span = sp,
                        path = path
                      })
                    else #pat ss := p1
                  end
              end
            else ()
          val fr' : elem_frame = {
            path = #path fr,
            inScopeNs = #inScopeNs fr,
            hasChildElem = #hasChildElem fr orelse not isEndTag,
            hasText = false,
            nonWsSeen = false,
            textBuf = NONE,
            textBytes = 0,
            textOverflow = false,
            textSpan = NONE
          }
        in
          #stack ss := fr' :: rest
        end

  fun mergeNs (parent : (string option * string) list, decls : (string option * string) list)
      : (string option * string) list =
    List.foldl (fn ((k, u), acc) =>
      let val f = List.filter (fn (k', _) => k' <> k) acc
      in if u = "" then f else (k, u) :: f end) parent decls

  fun feedStartElement (ss : stream_state,
                        name : XmlName.qname,
                        namespaces : (string option * string) list,
                        attributes : (XmlName.qname * string) list,
                        sp : XmlPos.span option) : unit =
    let
      val st = #st ss
      val ar = #ar st
    in
      if ! (#skipDepth ss) > 0 then
        #skipDepth ss := ! (#skipDepth ss) + 1
      else
        let
          val () = flushTextBeforeChild (ss, false)
          val parentPath = currentPath ss
          val elemUri = Option.getOpt (#uri name, "")
          val elemLoc = #localName name
          val elemPath = if parentPath = "/" then "/" ^ elemLoc else parentPath ^ "/" ^ elemLoc
          val parentNs =
            case ! (#stack ss) of
              fr :: _ => #inScopeNs fr
            | [] => [(SOME "xml", XmlName.xmlNamespace)]
          val inScope = mergeNs (parentNs, namespaces)
          val q = {uri = elemUri, localName = elemLoc}
          val qid = internQName (st, elemUri, elemLoc)
          val p0 = ! (#pat ss)
          val pOpen = startTagOpenDeriv (st, p0, q, qid)
        in
          if ! (#limitHit ar) then
            (addError (st, {
               code = "RNG-LIMIT-STATES",
               message = "Derivative state count exceeded maxPatternNodes (" ^ Int.toString (#maxNodes ar) ^ ")",
               expected = [],
               span = sp,
               path = elemPath
             });
             #skipDepth ss := 1)
          else if pOpen = idNotAllowed then
            (if p0 <> idNotAllowed then
               addError (st, {
                 code = "RNG-ELEM-UNEXPECTED",
                 message = "Element <" ^ fmtQ (elemUri, elemLoc) ^ "> not allowed here",
                 expected = collectExpected (st, p0),
                 span = sp,
                 path = elemPath
               })
             else ();
             #skipDepth ss := 1)
          else
            let
              val () = #pat ss := pOpen
              val ctx : DT.context = {
                namespaces = inScope,
                unparsedEntities = ! (#unparsedEntities st),
                notations = ! (#notations st)
              }
              (* Process supplied attributes *)
              fun stepAttr (aq : XmlName.qname, av : string) =
                let
                  val au = Option.getOpt (#uri aq, "")
                  val al = #localName aq
                  val attrQ = {uri = au, localName = al}
                  val attrPath = elemPath ^ "/@" ^ al
                  val () = recordAttrIds (st, q, attrQ, av, sp, attrPath)
                  val curP = ! (#pat ss)
                  val nextP = attDeriv (st, ctx, curP, attrQ, av, sp, attrPath)
                in
                  if nextP = idNotAllowed then
                    let
                      val () = addError (st, {
                        code = "RNG-ATTR-INVALID",
                        message = "Attribute @" ^ fmtQ (au, al) ^ "=\"" ^ av ^ "\" not allowed or invalid on <" ^ fmtQ (elemUri, elemLoc) ^ ">",
                        expected = collectExpected (st, curP),
                        span = sp,
                        path = attrPath
                      })
                      val recP = attRecoverNameDeriv (st, curP, attrQ)
                    in
                      if recP <> idNotAllowed then #pat ss := recP else ()
                    end
                  else #pat ss := nextP
                end
              val () = List.app stepAttr attributes
              (* Close start tag (check required attributes) *)
              val pBeforeClose = ! (#pat ss)
              val pClosed = startTagCloseDeriv (st, pBeforeClose)
              val () =
                if pClosed = idNotAllowed then
                  (addError (st, {
                     code = "RNG-ATTR-MISSING",
                     message = "Element <" ^ fmtQ (elemUri, elemLoc) ^ "> is missing required attribute(s)",
                     expected = collectExpected (st, pBeforeClose),
                     span = sp,
                     path = elemPath
                   });
                   #pat ss := stripAttrsRecover (ar, pBeforeClose))
                else #pat ss := pClosed
              val fr : elem_frame = {
                path = elemPath,
                inScopeNs = inScope,
                hasChildElem = false,
                hasText = false,
                nonWsSeen = false,
                textBuf = NONE,
                textBytes = 0,
                textOverflow = false,
                textSpan = NONE
              }
            in
              #stack ss := fr :: ! (#stack ss)
            end
        end
    end

  fun feedCharacters (ss : stream_state, text : string, sp : XmlPos.span option) : unit =
    if ! (#skipDepth ss) > 0 orelse size text = 0 then ()
    else
      case ! (#stack ss) of
        [] => ()
      | fr :: rest =>
          let
            val st = #st ss
            val ar = #ar st
            val needBuf = needsTextBuf (ar, ! (#pat ss))
            val nonWs = #nonWsSeen fr orelse not (isXmlWhitespace text)
            val newBytes = #textBytes fr + size text
            val (bufOpt, overflow) =
              if not needBuf then
                (* Zero-buffer O(1)-space streaming fast path for <text/> and element-only models! *)
                (NONE, false)
              else if #textOverflow fr orelse newBytes > #maxTextBytes st then
                (NONE, true)
              else
                let
                  val buf =
                    case #textBuf fr of
                      SOME b => b
                    | NONE => CharBuf.new (Int.max (32, size text))
                  val () = CharBuf.pushString (buf, text)
                in
                  (SOME buf, false)
                end
            val fr' : elem_frame = {
              path = #path fr,
              inScopeNs = #inScopeNs fr,
              hasChildElem = #hasChildElem fr,
              hasText = true,
              nonWsSeen = nonWs,
              textBuf = bufOpt,
              textBytes = newBytes,
              textOverflow = overflow,
              textSpan = case #textSpan fr of SOME _ => #textSpan fr | NONE => sp
            }
          in
            #stack ss := fr' :: rest
          end

  fun feedEndElement (ss : stream_state, sp : XmlPos.span option) : unit =
    if ! (#skipDepth ss) > 0 then
      #skipDepth ss := ! (#skipDepth ss) - 1
    else
      let
        val () = flushTextBeforeChild (ss, true)
        val st = #st ss
        val ar = #ar st
        val path = currentPath ss
        val p0 = ! (#pat ss)
        val p1 = endTagDeriv (st, p0)
        val () =
          if p1 = idNotAllowed then
            (if p0 <> idNotAllowed then
               addError (st, {
                 code = "RNG-END-INCOMPLETE",
                 message = "Incomplete content at end of element " ^ path,
                 expected = collectExpected (st, p0),
                 span = sp,
                 path = path
               })
             else ();
             #pat ss := forceEndTagDeriv (ar, p0))
          else #pat ss := p1
      in
        case ! (#stack ss) of
          _ :: rest => #stack ss := rest
        | [] => ()
      end

  fun finishSession (ss : stream_state, augOpt : Xml.document option) : validation_result =
    let
      val st = #st ss
      val ar = #ar st
      val () = verifyIdRefs st
      val pFinal = ! (#pat ss)
      val () =
        if null (! (#errorsRev st)) andalso not (isNullable (ar, pFinal)) then
          addError (st, {
            code = "RNG-DOC-INCOMPLETE",
            message = "Document did not match schema start pattern",
            expected = collectExpected (st, pFinal),
            span = NONE,
            path = "/"
          })
        else ()
      val errs = List.rev (! (#errorsRev st))
    in
      {
        valid = null errs,
        errors = errs,
        warnings = [],
        augmented = augOpt
      }
    end

  (* ---- Entry Points: Stream, Document, Xdm.node ---- *)

  fun validateStream (cs : compiled_schema, reader : XmlStream.reader) : validation_result =
    let
      val ss = mkStreamState cs
      val st = #st ss
      fun loop () =
        case (XmlStream.next reader
              handle XmlPos.XmlError e =>
                (addError (st, {
                   code = #code e,
                   message = XmlPos.formatError e,
                   expected = [],
                   span = SOME (#span e),
                   path = currentPath ss
                 });
                 NONE)) of
          NONE => ()
        | SOME (ev, sp) =>
            (case ev of
               XmlStream.Doctype {dtd, ...} =>
                 (#unparsedEntities st := List.map #name (XmlDtd.unparsedEntities dtd);
                  #notations st := List.map #name (XmlDtd.notations dtd);
                  loop ())
             | XmlStream.StartElement {name, namespaces, attributes, empty = _} =>
                 let
                   val ns = List.map (fn {prefix, uri} => (prefix, uri)) namespaces
                   val attrs = List.map (fn a => (#name a, #value a)) attributes
                 in
                   feedStartElement (ss, name, ns, attrs, SOME sp);
                   loop ()
                 end
             | XmlStream.Characters {text, ...} =>
                 (feedCharacters (ss, text, SOME sp); loop ())
             | XmlStream.EndElement _ =>
                 (feedEndElement (ss, SOME sp); loop ())
             | _ => loop ())
      val () = loop ()
    in
      finishSession (ss, NONE)
    end

  fun validateDocument (cs : compiled_schema, doc : Xml.document) : validation_result =
    let
      val ss = mkStreamState cs
      val st = #st ss
      val () =
        case #doctype doc of
          SOME dt =>
            (#unparsedEntities st := List.map #name (#unparsedEntities dt);
             #notations st := List.map #name (#notations dt))
        | NONE => ()
      fun walkElem (el : Xml.element) : unit =
        let
          val ns = List.map (fn {prefix, uri} => (prefix, uri)) (#namespaces el)
          val attrs = List.map (fn a => (#name a, #value a)) (#attributes el)
        in
          feedStartElement (ss, #name el, ns, attrs, NONE);
          List.app (fn n =>
            case n of
              Xml.Element ch => walkElem ch
            | Xml.Text s => feedCharacters (ss, s, NONE)
            | _ => ()) (#children el);
          feedEndElement (ss, NONE)
        end
      val () = walkElem (#root doc)
      val aug =
        if RngConfig.applyDefaultValuesOf (#config cs) then
          SOME (DC.augmentDocument (#compat cs) doc)
        else NONE
    in
      finishSession (ss, aug)
    end

  fun validateXdmNode (cs : compiled_schema, node : Xdm.node) : validation_result =
    let
      val doc = Xdm.toXmlDocument node
    in
      validateDocument (cs, doc)
    end
end
