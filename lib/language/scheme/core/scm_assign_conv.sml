(* Assignment conversion pass for ScmCore
   (docs/plans/language/scheme.md, M6).

   Boxes only lexical variables that appear as targets of `SetVar` using
   `$box`, `$box-ref`, and `$box-set!`, leaving immutable lexical variables
   as pure SSA bindings.

   Area: Languages *)
signature SCM_ASSIGN_CONV =
sig
  (* `assignedVars e` returns the set of variable stamps mutated by `SetVar` in `e`. *)
  val assignedVars : ScmCore.core_exp -> IntSet.set

  (* `convertExp e` eliminates every `SetVar` in `e` by boxing mutated locals. *)
  val convertExp : ScmCore.core_exp -> ScmCore.core_exp

  (* `convertProgram p` eliminates every `SetVar` in `p`. *)
  val convertProgram : ScmCore.program -> ScmCore.program
end

(* Implements: SCM_ASSIGN_CONV *)
structure ScmAssignConv :> SCM_ASSIGN_CONV =
struct
  structure C = ScmCore

  val assignedVars = C.assignedVars

  fun mkBegin [] = C.Lit C.CVoid
    | mkBegin [e] = e
    | mkBegin es =
        let
          fun flatten [] = []
            | flatten (C.Begin xs :: rest) = flatten xs @ flatten rest
            | flatten (x :: rest) = x :: flatten rest
        in
          case flatten es of
            [] => C.Lit C.CVoid
          | [x] => x
          | xs => C.Begin xs
        end

  fun convertExp (e : C.core_exp) : C.core_exp =
    let
      val assigned = C.assignedVars e
    in
      if IntSet.isEmpty assigned then e
      else
        let
          val nextStamp = ref (C.maxStampExp e + 1)
          fun fresh () =
            let val s = !nextStamp in
              nextStamp := s + 1;
              s
            end

          fun go (exp : C.core_exp) : C.core_exp =
            case exp of
              C.Lit _ => exp
            | C.Var v =>
                if IntSet.member (assigned, v) then
                  C.PrimOp ("$box-ref", [C.Var v], C.noSpan)
                else exp
            | C.Global _ => exp
            | C.SetVar (v, rhs) =>
                C.PrimOp ("$box-set!", [C.Var v, go rhs], C.noSpan)
            | C.SetGlobal (lib, slot, rhs) =>
                C.SetGlobal (lib, slot, go rhs)
            | C.Lam {id, name, clauses, span} =>
                let
                  fun convClause (ar, ps, body) =
                    let
                      val pairs =
                        List.map (fn p =>
                          if IntSet.member (assigned, p) then (p, SOME (fresh ()))
                          else (p, NONE)) ps
                      val ps' =
                        List.map (fn (p, opt) => case opt of SOME pRaw => pRaw | NONE => p) pairs
                      val boxBinds =
                        List.mapPartial (fn (p, opt) =>
                          case opt of
                            SOME pRaw => SOME (p, C.PrimOp ("$box", [C.Var pRaw], span))
                          | NONE => NONE) pairs
                      val body' = go body
                      val wrapped =
                        if null boxBinds then body'
                        else C.Let (boxBinds, body')
                    in
                      (ar, ps', wrapped)
                    end
                in
                  C.Lam {id = id, name = name, clauses = List.map convClause clauses, span = span}
                end
            | C.Let (bs, body) =>
                let
                  val bs' =
                    List.map (fn (v, rhs) =>
                      let val r = go rhs in
                        if IntSet.member (assigned, v) then
                          (v, C.PrimOp ("$box", [r], C.noSpan))
                        else (v, r)
                      end) bs
                in
                  C.Let (bs', go body)
                end
            | C.LetrecStar (bs, body) =>
                let
                  val hasMut = List.exists (fn (v, _) => IntSet.member (assigned, v)) bs
                in
                  if not hasMut then
                    C.LetrecStar (List.map (fn (v, rhs) => (v, go rhs)) bs, go body)
                  else
                    let
                      val mutVars = List.filter (fn (v, _) => IntSet.member (assigned, v)) bs
                      val boxAllocs =
                        List.map (fn (v, _) =>
                          (v, C.PrimOp ("$box", [C.PrimOp ("$uninit", [], C.noSpan)], C.noSpan))) mutVars
                      val unmutLams =
                        List.filter (fn (v, rhs) =>
                          not (IntSet.member (assigned, v)) andalso
                          (case rhs of C.Lam _ => true | _ => false)) bs
                      fun buildSeq [] = go body
                        | buildSeq ((v, rhs) :: rest) =
                            if IntSet.member (assigned, v) then
                              mkBegin [C.PrimOp ("$box-set!", [C.Var v, go rhs], C.noSpan),
                                       buildSeq rest]
                            else
                              case rhs of
                                C.Lam _ => buildSeq rest
                              | _ => C.Let ([(v, go rhs)], buildSeq rest)
                      val seq = buildSeq bs
                      val withLams =
                        if null unmutLams then seq
                        else C.LetrecStar (List.map (fn (v, rhs) => (v, go rhs)) unmutLams, seq)
                    in
                      C.Let (boxAllocs, withLams)
                    end
                end
            | _ => C.mapChildren go exp
        in
          go e
        end
    end

  fun convertProgram ({globals, init} : C.program) : C.program =
    {globals = globals, init = convertExp init}
end
