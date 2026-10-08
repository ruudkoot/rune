(* fromast.sml -- Rune's AST (src/frontend/ast.sml) to the spec's phrase
   terms, applying the derived forms of Appendix A and the implicit scoping
   of explicit type variables (4.6); `reduce` gives the reduced syntax of
   the dynamic semantics (6.1). *)
structure FromAst =
struct
  open Term
  structure A = Ast

  exception Unsupported of string

  fun con (c, args) = Con (c, args)
  val none = Con ("<>", [])
  fun some x = Con ("<>", [x])
  fun longid ((path, name) : A.longid) = (case path of [] => Str name | _ => Con ("long", List.map Str path @ [Str name]))
  fun tyvar v = Con ("tyvar", [Str v])
  fun lab (l : string) : term = if List.all Char.isDigit (String.explode l) andalso l <> "" then Int (valOf (Int.fromString l)) else Str l
  fun tyvarseq vs = Con ("tys", List.map tyvar vs)

  fun scon sc =
    case sc of
      A.SInt i => Con ("scon", [Str "int", Int (IntInf.toInt i)])
    | A.SWord w => Con ("scon", [Str "word", Int (IntInf.toInt w)])
    | A.SReal r => Con ("scon", [Str "real", Str r])
    | A.SString s => Con ("scon", [Str "string", Str s])
    | A.SWideString _ => raise Unsupported "wide string"
    | A.SChar c => Con ("scon", [Str "char", Int c])

  (* ---- expressions ---- *)
  fun atexpOf (e : term) : term = (case e of Con ("exp/atexp", [a]) => a | _ => con ("atexp/( exp )", [e]))
  fun expOf (a : term) : term = con ("exp/atexp", [a])
  fun varExp name = expOf (con ("atexp/longvid", [Str name]))
  fun app (f, a) = con ("exp/exp atexp", [f, atexpOf a])
  fun fnMatch rules = con ("exp/fn match", [matchOf rules])
  and matchOf [] = raise Unsupported "empty match"
    | matchOf [(p, e)] = con ("match/mrule <| match>", [con ("mrule/pat => exp", [p, e]), none])
    | matchOf ((p, e) :: rest) = con ("match/mrule <| match>", [con ("mrule/pat => exp", [p, e]), some (matchOf rest)])
  fun caseOf (e, rules) = app (expOf (atexpOf (fnMatch rules)), e)
  fun recordExp [] = expOf (con ("atexp/{ <exprow> }", [none]))
    | recordExp fields =
        let fun row [] = raise Unsupported "row"
              | row [(l, e)] = con ("exprow/lab = exp <, exprow>", [lab l, e, none])
              | row ((l, e) :: rest) = con ("exprow/lab = exp <, exprow>", [lab l, e, some (row rest)])
        in expOf (con ("atexp/{ <exprow> }", [some (row fields)])) end
  fun tupleExp es = recordExp (ListPair.zip (List.tabulate (List.length es, fn i => Int.toString (i + 1)), es))

  val wild = con ("pat/atpat", [con ("atpat/_", [])])
  fun varPat name = con ("pat/atpat", [con ("atpat/longvid", [Str name])])
  fun atpatOf (p : term) : term = (case p of Con ("pat/atpat", [a]) => a | _ => con ("atpat/( pat )", [p]))
  fun recordPat ([], false) = con ("pat/atpat", [con ("atpat/{ <patrow> }", [none])])
    | recordPat (fields, flex) =
        let fun row [] = if flex then con ("patrow/...", []) else raise Unsupported "row"
              | row [(l, p)] = con ("patrow/lab = pat <, patrow>", [lab l, p, if flex then some (con ("patrow/...", [])) else none])
              | row ((l, p) :: rest) = con ("patrow/lab = pat <, patrow>", [lab l, p, some (row rest)])
        in con ("pat/atpat", [con ("atpat/{ <patrow> }", [some (row fields)])]) end
  fun tuplePat ps = recordPat (ListPair.zip (List.tabulate (List.length ps, fn i => Int.toString (i + 1)), ps), false)

  val selCounter = ref 0
  fun freshName prefix = (selCounter := !selCounter + 1; prefix ^ Int.toString (!selCounter))

  fun exp (e : A.exp) : term =
    case e of
      A.EScon (sc, _, _) => expOf (con ("atexp/scon", [scon sc]))
    | A.EVar (id, _, _) => expOf (con ("atexp/longvid", [longid id]))
    | A.ERecord (fields, _) => recordExp (List.map (fn (l, e) => (l, exp e)) fields)
    | A.ETuple (es, _) => tupleExp (List.map exp es)
    | A.ESelect (lab, _, _) =>
        let val x = freshName "sel" in fnMatch [(recordPat ([(lab, varPat x)], true), varExp x)] end
    | A.EList (es, _, _) =>
        List.foldr (fn (e, acc) => app (varExp "::", tupleExp [exp e, acc])) (varExp "nil") es
    | A.ESeq (es, _) =>
        let fun seq [] = raise Unsupported "empty sequence"
              | seq [e] = exp e
              | seq (e :: rest) = caseOf (exp e, [(wild, seq rest)])
        in seq es end
    | A.ELet (decs, body, _) => expOf (con ("atexp/let dec in exp end", [decs' (decs, []), exp body]))
    | A.EApp (f, a, _) => app (exp f, exp a)
    | A.ETyped (e, t, _) => con ("exp/exp : ty", [exp e, ty t])
    | A.EAndalso (a, b, _) => caseOf (exp a, [(varPat "true", exp b), (varPat "false", varExp "false")])
    | A.EOrelse (a, b, _) => caseOf (exp a, [(varPat "true", varExp "true"), (varPat "false", exp b)])
    | A.EHandle (e, rules, _) => con ("exp/exp handle match", [exp e, matchOf (List.map mrule rules)])
    | A.ERaise (e, _) => con ("exp/raise exp", [exp e])
    | A.EIf (a, b, c, _) => caseOf (exp a, [(varPat "true", exp b), (varPat "false", exp c)])
    | A.EWhile _ => raise Unsupported "while"
    | A.ECase (e, rules, _) => caseOf (exp e, List.map mrule rules)
    | A.EFn (rules, _, _) => fnMatch (List.map mrule rules)
    | A.EPrim _ => raise Unsupported "_prim"
  and mrule (p, e) = (pat p, exp e)

  and pat (p : A.pat) : term =
    case p of
      A.PWild _ => wild
    | A.PScon (sc, _, _) => con ("pat/atpat", [con ("atpat/scon", [scon sc])])
    | A.PVar (id, _, _) => con ("pat/atpat", [con ("atpat/longvid", [longid id])])
    | A.PRecord (fields, flex, _, _) => recordPat (List.map (fn (l, p) => (l, pat p)) fields, flex)
    | A.PTuple (ps, _) => tuplePat (List.map pat ps)
    | A.PList (ps, _) => List.foldr (fn (p, acc) => con ("pat/longvid atpat", [Str "::", atpatOf (tuplePat [pat p, acc])])) (varPat "nil") ps
    | A.PApp (id, _, p, _) => con ("pat/longvid atpat", [longid id, atpatOf (pat p)])
    | A.PTyped (p, t, _) => con ("pat/pat : ty", [pat p, ty t])
    | A.PLayered (v, tyopt, p, _, _) => con ("pat/vid <: ty> as pat", [Str v, (case tyopt of SOME t => some (ty t) | NONE => none), pat p])

  and ty (t : A.ty) : term =
    case t of
      A.TyVar (v, _) => con ("ty/tyvar", [tyvar v])
    | A.TyRecord (fields, _) =>
        let fun row [] = raise Unsupported "tyrow"
              | row [(l, t)] = con ("tyrow/lab : ty <, tyrow>", [lab l, ty t, none])
              | row ((l, t) :: rest) = con ("tyrow/lab : ty <, tyrow>", [lab l, ty t, some (row rest)])
        in con ("ty/{ <tyrow> }", [case fields of [] => none | _ => some (row fields)]) end
    | A.TyTuple (ts, _) => ty (A.TyRecord (ListPair.zip (List.tabulate (List.length ts, fn i => Int.toString (i + 1)), ts), Source.noSpan))
    | A.TyCon (args, id, _) => con ("ty/tyseq longtycon", [Con ("tys", List.map ty args), longid id])
    | A.TyArrow (a, b, _) => con ("ty/ty -> ty", [ty a, ty b])

  (* ---- declarations ---- *)
  and decs' (ds : A.dec list, inScope : string list) : term =
    case ds of
      [] => con ("dec/", [])
    | [d] => dec (d, inScope)
    | d :: rest => con ("dec/dec <;> dec", [dec (d, inScope), decs' (rest, inScope)])

  and valbindOf (binds : (term * term) list) : term =
    case binds of
      [] => raise Unsupported "empty valbind"
    | [(p, e)] => con ("valbind/pat = exp <and valbind>", [p, e, none])
    | (p, e) :: rest => con ("valbind/pat = exp <and valbind>", [p, e, some (valbindOf rest)])

  (* Fig. 17: fun f p11 ... p1n = e1 | f p21 ... p2n = e2  ==>  f = fn x1 => ... => fn xn => case (x1, ..., xn) of (p11, ..., p1n) => e1 | ... *)
  and fundef ({name, clauses, ...} : A.fundef) : term * term =
    let
      val n = (case clauses of c :: _ => List.length (#pats c) | [] => 0)
      fun body ({pats, resty, body} : A.clause) = (case resty of SOME t => con ("exp/exp : ty", [exp body, ty t]) | NONE => exp body)
      val e =
        (case clauses of
           [c as {pats, ...}] =>
             List.foldr (fn (p, acc) => fnMatch [(pat p, acc)]) (body c) pats
         | _ =>
           if n = 1 then fnMatch (List.map (fn c => (pat (List.hd (#pats c)), body c)) clauses)
           else
             let val xs = List.tabulate (n, fn i => freshName "arg")
                 val scrut = tupleExp (List.map varExp xs)
                 val rules = List.map (fn c => (tuplePat (List.map pat (#pats c)), body c)) clauses
             in List.foldr (fn (x, acc) => fnMatch [(varPat x, acc)]) (caseOf (scrut, rules)) xs end)
    in (varPat name, e) end

  and dec (d : A.dec, inScope : string list) : term =
    case d of
      A.DVal (tvs, binds, _) =>
        let val tvs' = tvs @ implicitTyvars (List.concat (List.map (fn (p, e) => patTyvars p @ expTyvars e) binds), tvs @ inScope)
            val binds' = List.map (fn (p, e) => (pat p, exp e)) binds
        in con ("dec/val tyvarseq valbind", [tyvarseq tvs', valbindOf binds']) end
    | A.DValRec (tvs, binds, _) =>
        let val tvs' = tvs @ implicitTyvars (List.concat (List.map (fn (p, e) => patTyvars p @ expTyvars e) binds), tvs @ inScope)
            val binds' = List.map (fn (p, e) => (pat p, exp e)) binds
        in con ("dec/val tyvarseq valbind", [tyvarseq tvs', con ("valbind/rec valbind", [valbindOf binds'])]) end
    | A.DFun (tvs, fs, _) =>
        let val occ = List.concat (List.map (fn {clauses, ...} => List.concat (List.map (fn {pats, resty, body} => List.concat (List.map patTyvars pats) @ (case resty of SOME t => tyTyvars t | NONE => []) @ expTyvars body) clauses)) fs)
            val tvs' = tvs @ implicitTyvars (occ, tvs @ inScope)
        in con ("dec/val tyvarseq valbind", [tyvarseq tvs', con ("valbind/rec valbind", [valbindOf (List.map fundef fs)])]) end
    | A.DType (tbs, _) => con ("dec/type typbind", [typbind tbs])
    | A.DDatatype (dbs, [], _) => con ("dec/datatype datbind", [datbind dbs])
    | A.DDatatype _ => raise Unsupported "withtype"
    | A.DDatatypeRepl _ => raise Unsupported "datatype replication (rule 18, not in N)"
    | A.DAbstype _ => raise Unsupported "abstype"
    | A.DException (ebs, _) => con ("dec/exception exbind", [exbind ebs])
    | A.DLocal (d1, d2, _) => con ("dec/local dec in dec end", [decs' (d1, inScope), decs' (d2, inScope)])
    | A.DOpen _ => raise Unsupported "open (rule 22, not in N)"
    | A.DInfix _ => con ("dec/", [])
    | A.DInfixr _ => con ("dec/", [])
    | A.DNonfix _ => con ("dec/", [])
    | A.DOverload _ => con ("dec/", [])
    | A.DStructure _ => raise Unsupported "structure declaration inside a dec"
    | A.DSignature _ => raise Unsupported "signature declaration"
    | A.DFunctor _ => raise Unsupported "functor declaration inside a dec"

  and typbind (tbs : A.typbind list) : term =
    case tbs of
      [] => raise Unsupported "empty typbind"
    | {tyvars, name, ty = t, ...} :: rest =>
        con ("typbind/tyvarseq tycon = ty <and typbind>", [tyvarseq tyvars, Str name, ty t, (case rest of [] => none | _ => some (typbind rest))])
  and datbind (dbs : A.datbind list) : term =
    case dbs of
      [] => raise Unsupported "empty datbind"
    | {tyvars, name, cons, ...} :: rest =>
        con ("datbind/tyvarseq tycon = conbind <and datbind>",
             [tyvarseq tyvars, Str name, conbind cons, (case rest of [] => none | _ => some (datbind rest))])
  and conbind cons =
    case cons of
      [] => raise Unsupported "empty conbind"
    | (c, tyopt, _) :: rest =>
        con ("conbind/vid <of ty> <| conbind>", [Str c, (case tyopt of SOME t => some (ty t) | NONE => none), (case rest of [] => none | _ => some (conbind rest))])
  and exbind ebs =
    case ebs of
      [] => raise Unsupported "empty exbind"
    | A.ExnDecl (n, tyopt, _, _) :: rest =>
        con ("exbind/vid <of ty> <and exbind>", [Str n, (case tyopt of SOME t => some (ty t) | NONE => none), (case rest of [] => none | _ => some (exbind rest))])
    | A.ExnRepl _ :: _ => raise Unsupported "exception replication"

  (* ---- Section 4.6: the explicit type variables occurring unguarded in a value declaration ---- *)
  and implicitTyvars (occurring : string list, inScope : string list) : string list =
    let fun dedup ([], acc) = List.rev acc
          | dedup (x :: xs, acc) = if List.exists (fn y => y = x) acc orelse List.exists (fn y => y = x) inScope then dedup (xs, acc) else dedup (xs, x :: acc)
    in dedup (occurring, []) end
  and tyTyvars (t : A.ty) : string list =
    case t of
      A.TyVar (v, _) => [v]
    | A.TyRecord (fs, _) => List.concat (List.map (fn (_, t) => tyTyvars t) fs)
    | A.TyTuple (ts, _) => List.concat (List.map tyTyvars ts)
    | A.TyCon (ts, _, _) => List.concat (List.map tyTyvars ts)
    | A.TyArrow (a, b, _) => tyTyvars a @ tyTyvars b
  and patTyvars (p : A.pat) : string list =
    case p of
      A.PRecord (fs, _, _, _) => List.concat (List.map (fn (_, p) => patTyvars p) fs)
    | A.PTuple (ps, _) => List.concat (List.map patTyvars ps)
    | A.PList (ps, _) => List.concat (List.map patTyvars ps)
    | A.PApp (_, _, p, _) => patTyvars p
    | A.PTyped (p, t, _) => patTyvars p @ tyTyvars t
    | A.PLayered (_, tyopt, p, _, _) => (case tyopt of SOME t => tyTyvars t | NONE => []) @ patTyvars p
    | _ => []
  (* occurrences inside a smaller value declaration are guarded: not collected *)
  and expTyvars (e : A.exp) : string list =
    case e of
      A.ERecord (fs, _) => List.concat (List.map (fn (_, e) => expTyvars e) fs)
    | A.ETuple (es, _) => List.concat (List.map expTyvars es)
    | A.EList (es, _, _) => List.concat (List.map expTyvars es)
    | A.ESeq (es, _) => List.concat (List.map expTyvars es)
    | A.ELet (ds, e, _) => List.concat (List.map decTyvars ds) @ expTyvars e
    | A.EApp (f, a, _) => expTyvars f @ expTyvars a
    | A.ETyped (e, t, _) => expTyvars e @ tyTyvars t
    | A.EAndalso (a, b, _) => expTyvars a @ expTyvars b
    | A.EOrelse (a, b, _) => expTyvars a @ expTyvars b
    | A.EHandle (e, rules, _) => expTyvars e @ List.concat (List.map (fn (p, e) => patTyvars p @ expTyvars e) rules)
    | A.ERaise (e, _) => expTyvars e
    | A.EIf (a, b, c, _) => expTyvars a @ expTyvars b @ expTyvars c
    | A.ECase (e, rules, _) => expTyvars e @ List.concat (List.map (fn (p, e) => patTyvars p @ expTyvars e) rules)
    | A.EFn (rules, _, _) => List.concat (List.map (fn (p, e) => patTyvars p @ expTyvars e) rules)
    | _ => []
  and decTyvars (d : A.dec) : string list =
    case d of
      A.DVal _ => []            (* guarded *)
    | A.DValRec _ => []
    | A.DFun _ => []
    | A.DException (ebs, _) => List.concat (List.map (fn A.ExnDecl (_, SOME t, _, _) => tyTyvars t | _ => []) ebs)
    | A.DLocal (d1, d2, _) => List.concat (List.map decTyvars d1) @ List.concat (List.map decTyvars d2)
    | _ => []

  (* ---- Section 6.1: the reduced syntax for the dynamic semantics ---- *)
  fun reduce (t : term) : term =
    case t of
      Con ("exp/exp : ty", [e, _]) => reduce e
    | Con ("pat/pat : ty", [p, _]) => reduce p
    | Con ("pat/vid <: ty> as pat", [v, _, p]) => Con ("pat/vid <: ty> as pat", [v, none, reduce p])
    | Con ("conbind/vid <of ty> <| conbind>", [v, _, oo]) => Con ("conbind/vid <of ty> <| conbind>", [v, none, reduce oo])
    | Con ("exbind/vid <of ty> <and exbind>", [v, _, oo]) => Con ("exbind/vid <of ty> <and exbind>", [v, none, reduce oo])
    | Con (c, args) => Con (c, List.map reduce args)
    | _ => t

  (* ---- top-level declarations: the modules slice ---- *)
  datatype topdec = TopDec of term | TopStrDec of term | TopFunBind of term

  fun strexp (se : A.strexp) : term =
    case se of
      A.StrStruct (ds, _) => con ("strexp/struct strdec end", [strdecs ds])
    | A.StrId (id, _) => con ("strexp/longstrid", [longid id])
    | A.StrAscribe (e, sg, false, _) => con ("strexp/strexp : sigexp", [strexp e, sigexp sg])
    | A.StrAscribe (_, _, true, _) => raise Unsupported "opaque ascription :> (rule 53, not in N)"
    | A.StrApp (f, a, _, _) => con ("strexp/funid ( strexp )", [Str f, strexp a])
    | A.StrLet _ => raise Unsupported "let strexp (rule 55, not in N)"
  and sigexp (sg : A.sigexp) : term =
    case sg of
      A.SigSig (specs, _) => con ("sigexp/sig spec end", [specList specs])
    | A.SigId _ => raise Unsupported "signature identifier (rule 63, not in N)"
    | A.SigWhere _ => raise Unsupported "where type (rule 64, not in N)"
  and specList specs =
    case specs of
      [] => con ("spec/", [])
    | [sp] => specOne sp
    | sp :: rest => con ("spec/spec <;> spec", [specOne sp, specList rest])
  and specOne sp =
    case sp of
      A.SpecVal (ds, _) =>
        let fun chain [] = raise Unsupported "valdesc"
              | chain [(n, t, _)] = con ("valdesc/vid : ty <and valdesc>", [Str n, ty t, none])
              | chain ((n, t, _) :: rest) = con ("valdesc/vid : ty <and valdesc>", [Str n, ty t, some (chain rest)])
        in con ("spec/val valdesc", [chain ds]) end
    | A.SpecType (ds, _) => con ("spec/type typdesc", [typdesc ds])
    | A.SpecEqtype (ds, _) => con ("spec/type typdesc", [typdesc ds])
    | _ => raise Unsupported "specification form outside the slice (datatype/exception/structure/include/sharing specs)"
  and typdesc ds =
    case ds of
      [] => raise Unsupported "typdesc"
    | [(tvs, n, _)] => con ("typdesc/tyvarseq tycon <and typdesc>", [tyvarseq tvs, Str n, none])
    | (tvs, n, _) :: rest => con ("typdesc/tyvarseq tycon <and typdesc>", [tyvarseq tvs, Str n, some (typdesc rest)])
  and strdecs (ds : A.dec list) : term =
    case ds of
      [] => con ("strdec/", [])
    | [d] => strdec d
    | d :: rest => con ("strdec/strdec <;> strdec", [strdec d, strdecs rest])
  and strdec (d : A.dec) : term =
    case d of
      A.DStructure (bs, _) => con ("strdec/structure strbind", [strbind bs])
    | A.DSignature _ => raise Unsupported "signature declaration (rule 66, not in N)"
    | A.DFunctor _ => raise Unsupported "functor declaration inside a structure"
    | A.DLocal _ => raise Unsupported "local at structure level"
    | _ => con ("strdec/dec", [dec (d, [])])
  and strbind (bs : A.strbind list) =
    case bs of
      [] => raise Unsupported "empty strbind"
    | {name, strexp = se, ...} :: rest => con ("strbind/strid = strexp <and strbind>", [Str name, strexp se, (case rest of [] => none | _ => some (strbind rest))])
  and funbind (bs : A.funbind list) =
    case bs of
      [] => raise Unsupported "empty funbind"
    | ({name, param, paramSig, body, ...} : A.funbind) :: rest =>
        let val (strid, sg) = (case param of SOME p => (p, sigexp paramSig)
                                           | NONE => (* functor F (spec) = strexp  ==>  F (X : sig spec end) = let open X in strexp end; N has no open: only an empty spec is accepted *)
                                               (case paramSig of A.SigSig ([], _) => (freshName "X", sigexp paramSig) | _ => raise Unsupported "functor with a spec parameter (derived form needing open)"))
        in con ("funbind/funid ( strid : sigexp ) = strexp <and funbind>", [Str name, Str strid, sg, strexp body, (case rest of [] => none | _ => some (funbind rest))]) end

  fun topdec (d : A.dec) : topdec =
    case d of
      A.DStructure _ => TopStrDec (strdec d)
    | A.DFunctor (bs, _) => TopFunBind (funbind bs)
    | A.DSignature _ => raise Unsupported "signature declaration (rule 66/88, not in N)"
    | _ => TopDec (dec (d, []))
end
