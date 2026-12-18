(* Implements: CL_CORE_LINT *)
structure ClCoreLint :> CL_CORE_LINT =
struct
  structure C = ClCore

  exception LintError of string

  datatype phase =
      Raw
    | PostLower

  fun fail (msg : string) : 'a =
    raise LintError msg

  fun isValidScalar (c : int) : bool =
    c >= 0 andalso c <= 0x10FFFF andalso (c < 0xD800 orelse c > 0xDFFF)

  fun isRealConst (d : C.const_datum) : bool =
    case d of
      C.CFix _ => true
    | C.CRat _ => true
    | C.CSFloat _ => true
    | C.CDFloat _ => true
    | _ => false

  fun checkConst (allowGraph : bool) (d : C.const_datum) : unit =
    case d of
      C.CNil => ()
    | C.CT => ()
    | C.CChar c =>
        if isValidScalar c then ()
        else fail ("const_datum char out of Unicode scalar range: " ^ Int.toString c)
    | C.CStr _ => ()
    | C.CSym _ => ()
    | C.CFix _ => ()
    | C.CRat (_, q) =>
        if q > 0 then ()
        else fail ("const_datum rational has non-positive denominator: " ^ IntInf.toString q)
    | C.CSFloat _ => ()
    | C.CDFloat _ => ()
    | C.CComp (re, im) =>
        if isRealConst re andalso isRealConst im then (
          checkConst false re;
          checkConst false im
        ) else
          fail "const_datum complex component must be a real numeric constant"
    | C.CCons (a, b) => (checkConst false a; checkConst false b)
    | C.CVec v => Vector.app (checkConst false) v
    | C.CBitVec _ => ()
    | C.CPath _ => ()
    | C.CGraph {root, nodes} =>
        if not allowGraph then
          fail "const_datum nested CGraph is not permitted"
        else
          let
            val n = Vector.length nodes
            fun checkIdx (what : string, idx : int) : unit =
              if idx >= 0 andalso idx < n then ()
              else fail ("const_datum CGraph " ^ what ^ " index out of bounds: " ^ Int.toString idx)
          in
            if n = 0 then fail "const_datum CGraph has empty node vector"
            else (
              checkIdx ("root", root);
              Vector.appi (fn (_, gn) =>
                case gn of
                  C.GAtom atom => checkConst false atom
                | C.GCons (a, b) => (checkIdx ("car", a); checkIdx ("cdr", b))
                | C.GVec v => Vector.app (fn idx => checkIdx ("vec", idx)) v
              ) nodes
            )
          end

  fun checkNonNegDistinct (what : string, xs : int list) : unit =
    let
      fun loop ([], _) = ()
        | loop (x :: rest, seen) =
            if x < 0 then
              fail (what ^ " contains negative id/stamp " ^ Int.toString x)
            else if IntSet.member (seen, x) then
              fail (what ^ " contains duplicate id/stamp " ^ Int.toString x)
            else
              loop (rest, IntSet.add (seen, x))
    in
      loop (xs, IntSet.empty)
    end

  fun aritySpecToString (C.PrimExact n) = Int.toString n
    | aritySpecToString (C.PrimRange (lo, hi)) = Int.toString lo ^ ".." ^ Int.toString hi
    | aritySpecToString (C.PrimAtLeast n) = Int.toString n ^ "+"

  (* For PostLower: track whether a control transfer crosses a closure or unwind
     boundary relative to each active block/tagbody (stored as current depth
     vs. binder depth). *)
  type env = {
    lex : IntSet.set,
    depth : int,
    blocks : (int * bool) IntMap.map,
    tagbodies : (int * bool * IntSet.set) IntMap.map
  }

  val emptyEnv : env = {
    lex = IntSet.empty,
    depth = 0,
    blocks = IntMap.empty,
    tagbodies = IntMap.empty
  }

  fun addLex (e : env, v : int) : env =
    {lex = IntSet.add (#lex e, v), depth = #depth e, blocks = #blocks e, tagbodies = #tagbodies e}

  fun addLexOpt (e : env, NONE) : env = e
    | addLexOpt (e, SOME v) = addLex (e, v)

  fun addLexList (e : env, vs : int list) : env =
    {
      lex = List.foldl (fn (v, s) => IntSet.add (s, v)) (#lex e) vs,
      depth = #depth e,
      blocks = #blocks e,
      tagbodies = #tagbodies e
    }

  fun bumpDepth (e : env) : env =
    {lex = #lex e, depth = #depth e + 1, blocks = #blocks e, tagbodies = #tagbodies e}

  fun checkPhaseExp (ph : phase) (rootExp : C.cl_exp) : unit =
    let
      val checkEscapes = (ph = PostLower)

      fun checkLam (e : env, {id, spec, body, span, ...} : C.cl_lam) : unit =
        let
          val () =
            if id < 0 then
              fail ("lam has negative id " ^ Int.toString id ^ " at " ^ C.formatSpan span)
            else ()
          val allStamps = C.lambdaAllStamps spec
          val () = checkNonNegDistinct ("lam " ^ Int.toString id ^ " parameters", allStamps)
          val e0 = bumpDepth (addLexList (e, #req spec))
          val e1 =
            List.foldl (fn ({var, init, suppliedP}, acc) => (
              go (acc, init);
              addLexOpt (addLex (acc, var), suppliedP)
            )) e0 (#opt spec)
          val e2 = addLexOpt (e1, #rest spec)
          val e3 =
            List.foldl (fn ({var, init, suppliedP, ...}, acc) => (
              go (acc, init);
              addLexOpt (addLex (acc, var), suppliedP)
            )) e2 (#key spec)
          val e4 =
            List.foldl (fn ({var, init}, acc) => (
              go (acc, init);
              addLex (acc, var)
            )) e3 (#aux spec)
        in
          go (e4, body)
        end

      and go (e : env, exp : C.cl_exp) : unit =
        case exp of
          C.Lit d => checkConst true d
        | C.LexRef v =>
            if IntSet.member (#lex e, v) then ()
            else fail ("unbound lexical variable stamp " ^ Int.toString v)
        | C.LexSet (v, rhs) => (
            if IntSet.member (#lex e, v) then ()
            else fail ("lex-set references unbound lexical variable stamp " ^ Int.toString v);
            go (e, rhs)
          )
        | C.SpecRef _ => ()
        | C.SpecSet (_, rhs) => go (e, rhs)
        | C.SpecBind (bs, body) => (
            List.app (fn (_, rhs) => go (e, rhs)) bs;
            go (bumpDepth e, body)
          )
        | C.Progv (s, v, body) => (
            go (e, s);
            go (e, v);
            go (bumpDepth e, body)
          )
        | C.FunRef _ => ()
        | C.Lam lam => checkLam (e, lam)
        | C.App (f, args, _) => (
            go (e, f);
            List.app (fn a => go (e, a)) args
          )
        | C.MVCall (f, args, _) => (
            go (e, f);
            List.app (fn a => go (e, a)) args
          )
        | C.MVProg1 (first, rest) => (
            go (e, first);
            List.app (fn r => go (e, r)) rest
          )
        | C.Values es => (
            if List.length es > C.multipleValuesLimit then
              fail ("values expression returns " ^ Int.toString (List.length es) ^
                    " values, exceeding limit " ^ Int.toString C.multipleValuesLimit)
            else ();
            List.app (fn x => go (e, x)) es
          )
        | C.If (c, t, f) => (go (e, c); go (e, t); go (e, f))
        | C.Progn es => List.app (fn x => go (e, x)) es
        | C.Let (bs, body) =>
            let
              val bound = List.map #1 bs
              val () = checkNonNegDistinct ("let bindings", bound)
              val () = List.app (fn (_, rhs) => go (e, rhs)) bs
              val e' = addLexList (e, bound)
            in
              go (e', body)
            end
        | C.Labels (bs, body) =>
            if List.null bs then
              fail "labels must have at least one local function binding"
            else
              let
                val boundVars = List.map #1 bs
                val lamIds = List.map (fn (_, l) => #id l) bs
                val () = checkNonNegDistinct ("labels binding vars", boundVars)
                val () = checkNonNegDistinct ("labels lambda ids", lamIds)
                val e' = addLexList (e, boundVars)
              in
                List.app (fn (_, lam) => checkLam (e', lam)) bs;
                go (e', body)
              end
        | C.Block {id, escapes, body, span, ...} =>
            if id < 0 then
              fail ("block has negative id " ^ Int.toString id ^ " at " ^ C.formatSpan span)
            else if IntMap.member (#blocks e, id) then
              fail ("duplicate enclosing block id " ^ Int.toString id ^ " at " ^ C.formatSpan span)
            else
              let
                val e' = {
                  lex = #lex e,
                  depth = #depth e,
                  blocks = IntMap.insert (#blocks e, id, (#depth e, escapes)),
                  tagbodies = #tagbodies e
                }
              in
                go (e', body)
              end
        | C.ReturnFrom {id, value, span} => (
            case IntMap.find (#blocks e, id) of
              NONE =>
                fail ("return-from references unbound block id " ^ Int.toString id ^
                      " at " ^ C.formatSpan span)
            | SOME (bindDepth, escapes) =>
                if checkEscapes andalso #depth e > bindDepth andalso not escapes then
                  fail ("return-from to block id " ^ Int.toString id ^
                        " crosses closure/unwind boundary with escapes=false at " ^
                        C.formatSpan span)
                else ();
            go (e, value)
          )
        | C.Tagbody {id, escapes, entry, segments, span} =>
            if id < 0 then
              fail ("tagbody has negative id " ^ Int.toString id ^ " at " ^ C.formatSpan span)
            else if IntMap.member (#tagbodies e, id) then
              fail ("duplicate enclosing tagbody id " ^ Int.toString id ^ " at " ^ C.formatSpan span)
            else
              let
                val segIds = List.map #1 segments
                val () = checkNonNegDistinct ("tagbody " ^ Int.toString id ^ " segments", segIds)
                val segSet = List.foldl (fn (sid, s) => IntSet.add (s, sid)) IntSet.empty segIds
                val e' = {
                  lex = #lex e,
                  depth = #depth e,
                  blocks = #blocks e,
                  tagbodies = IntMap.insert (#tagbodies e, id, (#depth e, escapes, segSet))
                }
              in
                go (e', entry);
                List.app (fn (_, _, segBody) => go (e', segBody)) segments
              end
        | C.Go {tagbodyId, segId, span} => (
            case IntMap.find (#tagbodies e, tagbodyId) of
              NONE =>
                fail ("go references unbound tagbody id " ^ Int.toString tagbodyId ^
                      " at " ^ C.formatSpan span)
            | SOME (bindDepth, escapes, segSet) => (
                if IntSet.member (segSet, segId) then ()
                else fail ("go references unknown segment id " ^ Int.toString segId ^
                           " in tagbody " ^ Int.toString tagbodyId ^
                           " at " ^ C.formatSpan span);
                if checkEscapes andalso #depth e > bindDepth andalso not escapes then
                  fail ("go to tagbody id " ^ Int.toString tagbodyId ^
                        " crosses closure/unwind boundary with escapes=false at " ^
                        C.formatSpan span)
                else ()
              )
          )
        | C.Catch (tag, body, _) => (
            go (e, tag);
            go (bumpDepth e, body)
          )
        | C.Throw (tag, value, _) => (
            go (e, tag);
            go (e, value)
          )
        | C.UnwindProtect (prot, clean, _) => (
            go (bumpDepth e, prot);
            go (e, clean)
          )
        | C.LoadTimeValue {id, form, span, ...} => (
            if id < 0 then
              fail ("load-time-value has negative id " ^ Int.toString id ^
                    " at " ^ C.formatSpan span)
            else ();
            go (emptyEnv, form)
          )
        | C.PrimOp (nm, args, sp) =>
            let
              val argc = List.length args
            in
              case C.primOpArity nm of
                NONE => fail ("unknown primop \"" ^ nm ^ "\" at " ^ C.formatSpan sp)
              | SOME spec =>
                  if C.primOpAccepts (nm, argc) then
                    List.app (fn a => go (e, a)) args
                  else
                    fail ("primop \"" ^ nm ^ "\" expects " ^ aritySpecToString spec ^
                          " argument(s), got " ^ Int.toString argc ^ " at " ^ C.formatSpan sp)
            end
    in
      go (emptyEnv, rootExp)
    end

  fun checkPhase (ph : phase) ({init, ...} : C.program) : unit =
    checkPhaseExp ph init

  fun check (prog : C.program) : unit = checkPhase Raw prog

  fun checkExpPhase (ph : phase) (exp : C.cl_exp) : unit = checkPhaseExp ph exp

  fun checkExp (exp : C.cl_exp) : unit = checkExpPhase Raw exp
end
