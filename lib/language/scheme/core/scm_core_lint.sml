(* Static validator for ScmCore programs and expressions
   (docs/plans/language/scheme.md, M6).

   Verifies lexical scope closure, `Lam` arity and parameter distinctness,
   `Let`/`LetrecStar` binder distinctness, valid `PrimOp` names and arities,
   valid `Global`/`SetGlobal` slot references, constant datum well-formedness
   (including `CGraph` bounds and Unicode scalar ranges), and post-pass
   invariants (`PostLetrec`, `PostAssignConv`, `PostLower`).

   Area: Languages *)
signature SCM_CORE_LINT =
sig
  (* Raised when a `ScmCore` AST violates structural or phase invariants. *)
  exception LintError of string

  (* Lowering phase whose invariants are enforced. *)
  datatype phase =
      Raw             (* any well-formed ScmCore program *)
    | PostLetrec      (* every `LetrecStar` binds only `Lam` expressions *)
    | PostAssignConv  (* zero `SetVar` nodes remain *)
    | PostLower       (* both `PostLetrec` and `PostAssignConv` hold *)

  (* `check prog` validates `prog` under `Raw` invariants.

     Raises: `LintError` on the first violated invariant. *)
  val check : ScmCore.program -> unit

  (* `checkPhase ph prog` validates `prog` under phase `ph`.

     Raises: `LintError` on the first violated invariant. *)
  val checkPhase : phase -> ScmCore.program -> unit

  (* `checkExp e` validates a standalone closed expression `e` (with no globals)
     under `Raw` invariants.

     Raises: `LintError` on the first violated invariant. *)
  val checkExp : ScmCore.core_exp -> unit

  (* `checkExpPhase ph e` validates a standalone closed expression `e` under
     phase `ph`.

     Raises: `LintError` on the first violated invariant. *)
  val checkExpPhase : phase -> ScmCore.core_exp -> unit
end

(* Implements: SCM_CORE_LINT *)
structure ScmCoreLint :> SCM_CORE_LINT =
struct
  structure C = ScmCore

  exception LintError of string

  datatype phase =
      Raw
    | PostLetrec
    | PostAssignConv
    | PostLower

  fun fail (msg : string) : 'a =
    raise LintError msg

  fun isValidScalar (c : int) : bool =
    c >= 0 andalso c <= 0x10FFFF andalso (c < 0xD800 orelse c > 0xDFFF)

  fun isRealConst (d : C.const_datum) : bool =
    case d of
      C.CInt _ => true
    | C.CRat _ => true
    | C.CFlo _ => true
    | _ => false

  fun checkConst (allowGraph : bool) (d : C.const_datum) : unit =
    case d of
      C.CNull => ()
    | C.CBool _ => ()
    | C.CVoid => ()
    | C.CEof => ()
    | C.CChar c =>
        if isValidScalar c then ()
        else fail ("const_datum char out of Unicode scalar range: " ^ Int.toString c)
    | C.CSym _ => ()
    | C.CStr _ => ()
    | C.CBytes _ => ()
    | C.CInt _ => ()
    | C.CRat (_, q) =>
        if q > 0 then ()
        else fail ("const_datum rational has non-positive denominator: " ^ IntInf.toString q)
    | C.CFlo _ => ()
    | C.CComp (re, im) =>
        if isRealConst re andalso isRealConst im then (
          checkConst false re;
          checkConst false im
        ) else
          fail "const_datum complex component must be a real numeric constant"
    | C.CPair (a, b) => (checkConst false a; checkConst false b)
    | C.CVec v => Vector.app (checkConst false) v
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
                | C.GPair (a, b) => (checkIdx ("car", a); checkIdx ("cdr", b))
                | C.GVec v => Vector.app (fn idx => checkIdx ("vec", idx)) v
              ) nodes
            )
          end

  fun globalKey (lib : C.lib_ref, slot : int) : string =
    C.libRefToString lib ^ "#" ^ Int.toString slot

  fun checkDistinct (what : string, xs : int list) : unit =
    let
      fun loop ([], _) = ()
        | loop (x :: rest, seen) =
            if IntSet.member (seen, x) then
              fail (what ^ " contains duplicate variable stamp " ^ Int.toString x)
            else
              loop (rest, IntSet.add (seen, x))
    in
      loop (xs, IntSet.empty)
    end

  fun aritySpecToString (C.PrimExact n) = Int.toString n
    | aritySpecToString (C.PrimRange (lo, hi)) = Int.toString lo ^ ".." ^ Int.toString hi
    | aritySpecToString (C.PrimAtLeast n) = Int.toString n ^ "+"

  fun checkWithGlobals (ph : phase, globalSet : unit StringMap.map, allowGlobals : bool, exp : C.core_exp) : unit =
    let
      val noSetVar = (ph = PostAssignConv orelse ph = PostLower)
      val lamOnlyLetrec = (ph = PostLetrec orelse ph = PostLower)

      fun checkGlobal (what : string, lib : C.lib_ref, slot : int) : unit =
        if not allowGlobals then
          fail (what ^ " not allowed in closed expression check: " ^ C.libRefToString lib ^ " #" ^ Int.toString slot)
        else if slot < 0 then
          fail (what ^ " negative slot " ^ Int.toString slot)
        else
          case StringMap.find (globalSet, globalKey (lib, slot)) of
            SOME () => ()
          | NONE =>
              fail (what ^ " references undeclared global " ^ C.libRefToString lib ^ " #" ^ Int.toString slot)

      fun go (scope : IntSet.set, e : C.core_exp) : unit =
        case e of
          C.Lit d => checkConst true d
        | C.Var v =>
            if IntSet.member (scope, v) then ()
            else fail ("unbound lexical variable stamp " ^ Int.toString v)
        | C.Global (lib, slot) => checkGlobal ("global", lib, slot)
        | C.SetVar (v, rhs) => (
            if noSetVar then
              fail ("set-var on stamp " ^ Int.toString v ^ " violates post-assignment-conversion invariant")
            else ();
            if IntSet.member (scope, v) then ()
            else fail ("set-var references unbound variable stamp " ^ Int.toString v);
            go (scope, rhs)
          )
        | C.SetGlobal (lib, slot, rhs) => (
            checkGlobal ("set-global", lib, slot);
            go (scope, rhs)
          )
        | C.Lam {id, clauses, span, ...} => (
            if id < 0 then
              fail ("lam has negative id " ^ Int.toString id ^ " at " ^ C.formatSpan span)
            else ();
            List.app (fn (ar, ps, body) =>
              let
                val expected = C.arityParamCount ar
                val arOk =
                  case ar of
                    C.Fixed n => n >= 0
                  | C.AtLeast n => n >= 0
                val () =
                  if arOk then ()
                  else fail ("lam " ^ Int.toString id ^ " has negative arity at " ^ C.formatSpan span)
                val () =
                  if List.length ps = expected then ()
                  else
                    fail ("lam " ^ Int.toString id ^ " clause arity " ^ C.arityToString ar ^
                          " expects " ^ Int.toString expected ^ " parameter(s), got " ^
                          Int.toString (List.length ps) ^ " at " ^ C.formatSpan span)
                val () = checkDistinct ("lam " ^ Int.toString id ^ " parameters", ps)
                val scope' = List.foldl (fn (p, s) => IntSet.add (s, p)) scope ps
              in
                go (scope', body)
              end
            ) clauses
          )
        | C.App (f, args, _) => (
            go (scope, f);
            List.app (fn a => go (scope, a)) args
          )
        | C.If (c, t, el) => (
            go (scope, c);
            go (scope, t);
            go (scope, el)
          )
        | C.Begin es => List.app (fn x => go (scope, x)) es
        | C.Let (bs, body) =>
            let
              val bound = List.map #1 bs
              val () = checkDistinct ("let bindings", bound)
              val () = List.app (fn (_, rhs) => go (scope, rhs)) bs
              val scope' = List.foldl (fn (v, s) => IntSet.add (s, v)) scope bound
            in
              go (scope', body)
            end
        | C.LetrecStar (bs, body) =>
            let
              val bound = List.map #1 bs
              val () = checkDistinct ("letrec* bindings", bound)
              val scope' = List.foldl (fn (v, s) => IntSet.add (s, v)) scope bound
              val () =
                List.app (fn (v, rhs) => (
                  if lamOnlyLetrec then
                    case rhs of
                      C.Lam _ => ()
                    | _ =>
                        fail ("letrec* binding " ^ Int.toString v ^
                              " is not a pure lambda after letrec* fixing")
                  else ();
                  go (scope', rhs)
                )) bs
            in
              go (scope', body)
            end
        | C.PrimOp (nm, args, sp) =>
            let
              val argc = List.length args
            in
              case C.primOpArity nm of
                NONE => fail ("unknown primop \"" ^ nm ^ "\" at " ^ C.formatSpan sp)
              | SOME spec =>
                  if C.primOpAccepts (nm, argc) then
                    List.app (fn a => go (scope, a)) args
                  else
                    fail ("primop \"" ^ nm ^ "\" expects " ^ aritySpecToString spec ^
                          " argument(s), got " ^ Int.toString argc ^ " at " ^ C.formatSpan sp)
            end
        | C.CallCC (f, _) => go (scope, f)
        | C.Values es => List.app (fn x => go (scope, x)) es
        | C.CallWithValues (p, c, _) => (go (scope, p); go (scope, c))
        | C.DynamicWind (b, t, a, _) => (go (scope, b); go (scope, t); go (scope, a))
        | C.WithExnHandler (h, t, _) => (go (scope, h); go (scope, t))
        | C.Raise (ex, _) => go (scope, ex)
        | C.RaiseContinuable (ex, _) => go (scope, ex)
    in
      go (IntSet.empty, exp)
    end

  fun checkPhase (ph : phase) ({globals, init} : C.program) : unit =
    let
      val globalSet =
        List.foldl (fn ((lib, slot, _), m) =>
          if slot < 0 then
            fail ("global slot must be non-negative: " ^ C.libRefToString lib ^ " #" ^ Int.toString slot)
          else
            let val k = globalKey (lib, slot) in
              if StringMap.member (m, k) then
                fail ("duplicate global slot " ^ k)
              else
                StringMap.insert (m, k, ())
            end
        ) StringMap.empty globals
    in
      checkWithGlobals (ph, globalSet, true, init)
    end

  fun check (prog : C.program) : unit = checkPhase Raw prog

  fun checkExpPhase (ph : phase) (exp : C.core_exp) : unit =
    checkWithGlobals (ph, StringMap.empty, false, exp)

  fun checkExp (exp : C.core_exp) : unit = checkExpPhase Raw exp
end
