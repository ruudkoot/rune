(* The text of a node from its parts, with a way to write its children. *)
functor TermTextFn (S : TERM_STORE) : TERM_TEXT where type store = S.store where type term = S.term =
struct
  type store = S.store
  type term = S.term

  fun number t = "#" ^ Int.toString (S.number t)

  fun seq show v = "[" ^ String.concatWith " " (map show (Vector.foldr (op ::) [] v)) ^ "]"
  val ints = seq Int.toString

  (* The words of a node, its children written by `child`. *)
  fun words child (s, t) =
    let
      val n = S.node (s, t)
      val int = Int.toString
      val terms = seq child
      fun scope {binders, body} = "{" ^ ints binders ^ " " ^ child body ^ "}"
      fun block {binders, types, bodies} = [ints binders, terms types, terms bodies]
      val parts =
        case S.kind n of
          TermKind.Var => [int (S.index (s, n))]
        | TermKind.Named => [int (S.name (s, n))]
        | TermKind.Sort => [int (S.universe (s, n))]
        | TermKind.Const => [int (S.name (s, n)), int (S.instance (s, n))]
        | TermKind.Ind => [int (S.name (s, n)), int (S.instance (s, n))]
        | TermKind.Con => [int (S.name (s, n)), int (S.instance (s, n))]
        | TermKind.App => [child (S.function (s, n)), child (S.argument (s, n))]
        | TermKind.Apps => [child (S.function (s, n)), terms (S.arguments (s, n))]
        | TermKind.Lam => [int (S.binder (s, n)), child (S.ty (s, n)), child (S.body (s, n))]
        | TermKind.Pi => [int (S.binder (s, n)), child (S.ty (s, n)), child (S.body (s, n))]
        | TermKind.Let =>
            [int (S.binder (s, n)), child (S.ty (s, n)), child (S.value (s, n)), child (S.body (s, n))]
        | TermKind.Proj => [int (S.name (s, n)), int (S.field (s, n)), child (S.subject (s, n))]
        | TermKind.Cast => [int (S.how (s, n)), child (S.subject (s, n)), child (S.ty (s, n))]
        | TermKind.Case =>
            let
              val {family, instance, relevance, params, motive, indices, subject, branches} =
                S.match (s, n)
            in
              [int family, int instance, int relevance, terms params, scope motive,
               case indices of NONE => "-" | SOME v => terms v,
               child subject, seq scope branches]
            end
        | TermKind.Fix =>
            let val {decreasing, index, block = b} = S.fixpoint (s, n)
            in ints decreasing :: int index :: block b
            end
        | TermKind.CoFix =>
            let val {index, block = b} = S.cofixpoint (s, n)
            in int index :: block b
            end
        | TermKind.Array =>
            let val {instance, elements, default, ty} = S.elements (s, n)
            in [int instance, terms elements, child default, child ty]
            end
        | TermKind.Nat => [IntInf.toString (S.natural (s, n))]
        | TermKind.Int => ["0x" ^ Word64.toString (S.word (s, n))]
        | TermKind.Float => ["0x" ^ Word64.toString (S.word (s, n))]
        | TermKind.Str => ["\"" ^ String.toString (S.text (s, n)) ^ "\""]
        | TermKind.Bytes => ["\"" ^ String.toString (S.text (s, n)) ^ "\""]
    in
      String.concatWith " " (TermKind.toString (S.kind n) :: parts)
    end

  val node = words number

  fun term depth (s, t) =
    if depth <= 0 then number t
    else "(" ^ words (fn t => term (depth - 1) (s, t)) (s, t) ^ ")"
end
