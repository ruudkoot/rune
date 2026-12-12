(* Implements: PL_AST *)
structure PlAst :> PL_AST =
struct
  datatype term =
      Var of string * PlSource.span
    | Anon of PlSource.span
    | Atom of string * PlSource.span
    | Int of IntInf.int * PlSource.span
    | Float of real * PlSource.span
    | Rat of (IntInf.int * IntInf.int) * PlSource.span
    | String of string * PlSource.span
    | Compound of string * term list * PlSource.span
    | Dict of term * (string * term) list * PlSource.span

  datatype program_item =
      Directive of term * PlSource.span
    | Clause of term * PlSource.span

  fun spanOf t =
    case t of
      Var (_, sp) => sp
    | Anon sp => sp
    | Atom (_, sp) => sp
    | Int (_, sp) => sp
    | Float (_, sp) => sp
    | Rat (_, sp) => sp
    | String (_, sp) => sp
    | Compound (_, _, sp) => sp
    | Dict (_, _, sp) => sp

  fun itemSpan (Directive (_, sp)) = sp
    | itemSpan (Clause (_, sp)) = sp

  fun mkNil sp = Atom ("[]", sp)

  fun mkCons (h, t, sp) = Compound (".", [h, t], sp)

  fun mkListTail ([], tail, _) = tail
    | mkListTail ([x], tail, sp) = Compound (".", [x, tail], sp)
    | mkListTail (x :: xs, tail, sp) =
        let val rest = mkListTail (xs, tail, sp)
        in Compound (".", [x, rest], PlSource.join (spanOf x, sp)) end

  fun mkList ([], sp) = Atom ("[]", sp)
    | mkList (xs, sp) = mkListTail (xs, Atom ("[]", sp), sp)

  fun mkCurly (inner, sp) = Compound ("{}", [inner], sp)

  fun asList (Atom ("[]", _)) = SOME ([], NONE)
    | asList (Compound (".", [h, t], _)) =
        let
          fun collect (Atom ("[]", _), acc) = (List.rev acc, NONE)
            | collect (Compound (".", [x, rest], _), acc) = collect (rest, x :: acc)
            | collect (tail, acc) = (List.rev acc, SOME tail)
        in
          SOME (collect (t, [h]))
        end
    | asList _ = NONE

  fun realSame (a, b) =
    if Real.isNan a andalso Real.isNan b then true
    else Real.== (a, b) andalso Real.signBit a = Real.signBit b

  fun listAll2 _ ([], []) = true
    | listAll2 f (x :: xs, y :: ys) = f (x, y) andalso listAll2 f (xs, ys)
    | listAll2 _ _ = false

  fun equal (a, b) =
    case (a, b) of
      (Var (x, _), Var (y, _)) => x = y
    | (Anon _, Anon _) => true
    | (Atom (x, _), Atom (y, _)) => x = y
    | (Int (x, _), Int (y, _)) => x = y
    | (Float (x, _), Float (y, _)) => realSame (x, y)
    | (Rat ((p1, q1), _), Rat ((p2, q2), _)) => p1 = p2 andalso q1 = q2
    | (String (x, _), String (y, _)) => x = y
    | (Compound (f1, xs, _), Compound (f2, ys, _)) =>
        f1 = f2 andalso listAll2 equal (xs, ys)
    | (Dict (t1, kvs1, _), Dict (t2, kvs2, _)) =>
        equal (t1, t2)
        andalso listAll2 (fn ((k1, v1), (k2, v2)) => k1 = k2 andalso equal (v1, v2)) (kvs1, kvs2)
    | _ => false

  fun itemEqual (Directive (a, _), Directive (b, _)) = equal (a, b)
    | itemEqual (Clause (a, _), Clause (b, _)) = equal (a, b)
    | itemEqual _ = false

  fun stripSpans t =
    case t of
      Var (x, _) => Var (x, PlSource.noSpan)
    | Anon _ => Anon PlSource.noSpan
    | Atom (x, _) => Atom (x, PlSource.noSpan)
    | Int (x, _) => Int (x, PlSource.noSpan)
    | Float (x, _) => Float (x, PlSource.noSpan)
    | Rat (r, _) => Rat (r, PlSource.noSpan)
    | String (s, _) => String (s, PlSource.noSpan)
    | Compound (f, args, _) => Compound (f, List.map stripSpans args, PlSource.noSpan)
    | Dict (tag, kvs, _) =>
        Dict (stripSpans tag, List.map (fn (k, v) => (k, stripSpans v)) kvs, PlSource.noSpan)
end
