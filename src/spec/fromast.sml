(* fromast.sml -- Rune's AST (src/frontend/ast.sml) to the spec's phrase
   terms, applying the derived forms of Appendix A and the implicit scoping
   of explicit type variables (4.6); `reduce` gives the reduced syntax of
   the dynamic semantics (6.1).  Every phrase carries the start offset of
   its span as a position wrapper (term.sml); the syntactic restrictions of
   2.9 that the rules do not express are checked here (restrict), with
   Rune's wording so that tests/spec/kinds.txt maps them. *)
structure FromAst =
struct
  open Term
  structure A = Ast

  (* a program the oracle rejects before the rules see it: offset, message *)
  exception Rejected of int * string
  fun reject (sp : Source.span, msg) = raise Rejected (#start sp, msg)
  fun unsupported (sp : Source.span, what) = raise Rejected (#start sp, "not supported by the oracle: " ^ what)

  fun con (c, args) = Con (c, args)
  val none = Con ("<>", [])
  fun some x = Con ("<>", [x])
  fun at (sp : Source.span, t : term) = withPos (#start sp, t)
  fun stripPos t = (case t of Con ("@pos", [_, x]) => stripPos x | _ => t)
  fun longid ((path, name) : A.longid) = (case path of [] => Str name | _ => Con ("long", List.map Str path @ [Str name]))
  fun tyvar v = Con ("tyvar", [Str v])
  fun lab (l : string) : term = if List.all Char.isDigit (String.explode l) andalso l <> "" then Int (valOf (IntInf.fromString l)) else Str l
  fun tyvarseq vs = Con ("tys", List.map tyvar vs)

  (* the primitives the library names (_prim "NAME" : ty), for the basis; and how many `_prim` forms the conversion met since
     the counter was last cleared, so that a program's use of the form is seen whether or not the library named the primitive *)
  val primsUsed : string list ref = ref []
  val primForms = ref 0

  (* Section 2.2 and readings E.scon, E.classes and int.width: a constant carries its position, so that the driver can check
     it against the type it resolves to at the end of the top-level declaration (the width of that type's constants: int
     and word are 63 bits, Int64.int and Word64.word 64, the library's types what their `_overload` says) and rewrite
     it for a type whose constants a function of the library reads (specmain.sml, literals); a string or character
     constant with a code point above 255 (the kinds wstring and wchar) can only be of a wide type *)
  fun scon (sc, sp) =
    at (sp,
        case sc of
          A.SInt i => Con ("scon", [Str "int", Int i])
        | A.SWord w => Con ("scon", [Str "word", Int w])
        | A.SReal r => Con ("scon", [Str "real", Str r])
        | A.SString s => Con ("scon", [Str "string", Str s])
        | A.SWideString cs => Con ("scon", [Str "wstring", Con ("codes", List.map ofInt cs)])
        | A.SChar c => if c > 255 then Con ("scon", [Str "wchar", ofInt c]) else Con ("scon", [Str "char", ofInt c]))

  (* ---- expressions ---- *)
  fun atexpOf (e : term) : term = (case stripPos e of Con ("exp/atexp", [a]) => a | _ => con ("atexp/( exp )", [e]))
  fun expOf (a : term) : term = con ("exp/atexp", [a])
  fun varExp name = expOf (con ("atexp/longvid", [Str name]))
  fun app (f, a) = con ("exp/exp atexp", [f, atexpOf a])
  fun posOfRule ((p, _) : term * term) = (case posOf p of SOME q => q | NONE => 0)
  fun matchOf [] = raise Fail "empty match"
    | matchOf [(p, e)] = withPos (posOfRule (p, e), con ("match/mrule <| match>", [withPos (posOfRule (p, e), con ("mrule/pat => exp", [p, e])), none]))
    | matchOf ((p, e) :: rest) = withPos (posOfRule (p, e), con ("match/mrule <| match>", [withPos (posOfRule (p, e), con ("mrule/pat => exp", [p, e])), some (matchOf rest)]))
  fun fnMatch (sp, rules) = at (sp, con ("exp/fn match", [matchOf rules]))
  fun caseOf (sp, e, rules) = at (sp, app (expOf (atexpOf (fnMatch (sp, rules))), e))
  fun recordExp [] = expOf (con ("atexp/{ <exprow> }", [none]))
    | recordExp fields =
        let fun row [] = raise Fail "row"
              | row [(l, e)] = con ("exprow/lab = exp <, exprow>", [lab l, e, none])
              | row ((l, e) :: rest) = con ("exprow/lab = exp <, exprow>", [lab l, e, some (row rest)])
        in expOf (con ("atexp/{ <exprow> }", [some (row fields)])) end
  fun tupleExp es = recordExp (ListPair.zip (List.tabulate (List.length es, fn i => Int.toString (i + 1)), es))

  val wild = con ("pat/atpat", [con ("atpat/_", [])])
  fun varPat name = con ("pat/atpat", [con ("atpat/longvid", [Str name])])
  fun atpatOf (p : term) : term = (case stripPos p of Con ("pat/atpat", [a]) => a | _ => con ("atpat/( pat )", [p]))
  fun recordPat ([], false) = con ("pat/atpat", [con ("atpat/{ <patrow> }", [none])])
    | recordPat (fields, flex) =
        let fun row [] = if flex then con ("patrow/...", []) else raise Fail "row"
              | row [(l, p)] = con ("patrow/lab = pat <, patrow>", [lab l, p, if flex then some (con ("patrow/...", [])) else none])
              | row ((l, p) :: rest) = con ("patrow/lab = pat <, patrow>", [lab l, p, some (row rest)])
        in con ("pat/atpat", [con ("atpat/{ <patrow> }", [some (row fields)])]) end
  fun tuplePat ps = recordPat (ListPair.zip (List.tabulate (List.length ps, fn i => Int.toString (i + 1)), ps), false)

  val selCounter = ref 0
  fun freshName prefix = (selCounter := !selCounter + 1; prefix ^ Int.toString (!selCounter))

  (* ---- the explicit type variables in scope (4.6, restriction 2.9.scoping) ---- *)
  val scope : string list ref = ref []
  fun inScope v = List.exists (fn w => w = v) (!scope)
  (* the readings of the restrictions over the parse (specmain.sml sets them from the engine words in force): 4.4.scoped
     admits a scoped type variable in a typbind or datbind; 2.9.exn-tyvars requires an exbind's type variables scoped *)
  val closedScoped = ref true
  val exnTyvarsBound = ref false

  (* ---- restriction 2.9: duplicates and reserved identifiers ---- *)
  fun dupOf (xs : string list) : string option =
    let fun go [] = NONE | go (x :: rest) = if List.exists (fn y => y = x) rest then SOME x else go rest in go xs end
  val reservedVids = ["true", "false", "nil", "::", "ref"]
  fun checkLabels (sp, labels : string list) =
    (case dupOf labels of SOME l => reject (sp, "duplicate record label " ^ l) | NONE => ())

  (* the variables a pattern binds (every vid that is not a constructor; the elaboration decides constructor status, 2.9 only
     needs the reserved ones and duplicates across bindings, where a constructor cannot occur twice either) *)
  fun patVarsAst (p : A.pat) : (string * Source.span) list =
    case p of
      A.PVar (([], v), _, sp) => if List.exists (fn r => r = v) reservedVids then [] else [(v, sp)]     (* true, nil, ... are constructors (2.9) *)
    | A.PVar _ => []
    | A.PRecord (fs, _, _, _) => List.concat (List.map (fn (_, p) => patVarsAst p) fs)
    | A.PTuple (ps, _) => List.concat (List.map patVarsAst ps)
    | A.PList (ps, _) => List.concat (List.map patVarsAst ps)
    | A.PApp (_, _, p, _) => patVarsAst p
    | A.PTyped (p, _, _) => patVarsAst p
    | A.PLayered (v, _, p, _, sp) => (v, sp) :: patVarsAst p
    | _ => []

  fun exp (e : A.exp) : term = at (A.spanOfExp e, exp' e)
  and exp' (e : A.exp) : term =
    case e of
      A.EScon (sc, _, sp) => expOf (con ("atexp/scon", [scon (sc, sp)]))
    | A.EVar (id, _, _) => expOf (con ("atexp/longvid", [longid id]))
    | A.ERecord (fields, sp) => (checkLabels (sp, List.map #1 fields); recordExp (List.map (fn (l, e) => (l, exp e)) fields))
    | A.ETuple (es, _) => tupleExp (List.map exp es)
    | A.ESelect (lab, _, sp) =>
        let val x = freshName "sel" in fnMatch (sp, [(recordPat ([(lab, varPat x)], true), varExp x)]) end
    | A.EList (es, _, _) =>
        List.foldr (fn (e, acc) => app (varExp "::", tupleExp [exp e, acc])) (varExp "nil") es
    | A.ESeq (es, sp) =>
        let fun seq [] = raise Fail "empty sequence"
              | seq [e] = exp e
              | seq (e :: rest) = caseOf (sp, exp e, [(wild, seq rest)])
        in seq es end
    | A.ELet (decs, body, _) => expOf (con ("atexp/let dec in exp end", [decs' decs, exp body]))
    | A.EApp (f, a, _) => app (exp f, exp a)
    | A.ETyped (e, t, _) => con ("exp/exp : ty", [exp e, ty t])
    | A.EAndalso (a, b, sp) => caseOf (sp, exp a, [(varPat "true", exp b), (varPat "false", varExp "false")])
    | A.EOrelse (a, b, sp) => caseOf (sp, exp a, [(varPat "true", varExp "true"), (varPat "false", exp b)])
    | A.EHandle (e, rules, _) => con ("exp/exp handle match", [exp e, matchOf (List.map mrule rules)])
    | A.ERaise (e, _) => con ("exp/raise exp", [exp e])
    | A.EIf (a, b, c, sp) => caseOf (sp, exp a, [(varPat "true", exp b), (varPat "false", exp c)])
    | A.EWhile (c, b, sp) =>
        (* Figure 15: while exp1 do exp2 ==> let val rec vid = fn () => if exp1 then (exp2; vid ()) else () in vid () end *)
        let val v = freshName "while"
            val unitE = recordExp []
            val callV = app (varExp v, unitE)
            val body = caseOf (sp, exp c, [(varPat "true", caseOf (sp, exp b, [(wild, callV)])), (varPat "false", unitE)])
            val fnV = fnMatch (sp, [(recordPat ([], false), body)])
            val d = con ("dec/val tyvarseq valbind", [tyvarseq [], con ("valbind/rec valbind", [con ("valbind/pat = exp <and valbind>", [varPat v, fnV, none])])])
        in expOf (con ("atexp/let dec in exp end", [at (sp, d), callV])) end
    | A.ECase (e, rules, sp) => caseOf (sp, exp e, List.map mrule rules)
    | A.EFn (rules, _, sp) => fnMatch (sp, List.map mrule rules)
    | A.EPrim (name, t, _, sp) =>
        (* _prim "NAME" : ty is the basic value NAME at the type ty: an identifier of the initial basis (basis.sml) with a scheme
           general enough, constrained by the type *)
        (if List.exists (fn n => n = name) (!primsUsed) then () else primsUsed := name :: !primsUsed;
         primForms := !primForms + 1;
         con ("exp/exp : ty", [at (sp, expOf (con ("atexp/longvid", [Str ("_prim:" ^ name)]))), ty t]))
  and mrule (p, e) = (pat p, exp e)

  and pat (p : A.pat) : term = at (A.spanOfPat p, pat' p)
  and pat' (p : A.pat) : term =
    case p of
      A.PWild _ => wild
    | A.PScon (sc, _, sp) => con ("pat/atpat", [con ("atpat/scon", [scon (sc, sp)])])
    | A.PVar (id, _, _) => con ("pat/atpat", [con ("atpat/longvid", [longid id])])
    | A.PRecord (fields, flex, _, sp) => (checkLabels (sp, List.map #1 fields); recordPat (List.map (fn (l, p) => (l, pat p)) fields, flex))
    | A.PTuple (ps, _) => tuplePat (List.map pat ps)
    | A.PList (ps, _) => List.foldr (fn (p, acc) => con ("pat/longvid atpat", [Str "::", atpatOf (tuplePat [pat p, acc])])) (varPat "nil") ps
    | A.PApp (id, _, p, _) => con ("pat/longvid atpat", [longid id, atpatOf (pat p)])
    | A.PTyped (p, t, _) => con ("pat/pat : ty", [pat p, ty t])
    | A.PLayered (v, tyopt, p, _, _) => con ("pat/vid <: ty> as pat", [Str v, (case tyopt of SOME t => some (ty t) | NONE => none), pat p])

  and ty (t : A.ty) : term = at (A.spanOfTy t, ty' t)
  and ty' (t : A.ty) : term =
    case t of
      A.TyVar (v, _) => con ("ty/tyvar", [tyvar v])
    | A.TyRecord (fields, sp) =>
        let val _ = checkLabels (sp, List.map #1 fields)
            fun row [] = raise Fail "tyrow"
              | row [(l, t)] = con ("tyrow/lab : ty <, tyrow>", [lab l, ty t, none])
              | row ((l, t) :: rest) = con ("tyrow/lab : ty <, tyrow>", [lab l, ty t, some (row rest)])
        in con ("ty/{ <tyrow> }", [case fields of [] => none | _ => some (row fields)]) end
    | A.TyTuple (ts, sp) => ty' (A.TyRecord (ListPair.zip (List.tabulate (List.length ts, fn i => Int.toString (i + 1)), ts), sp))
    | A.TyCon (args, id, _) => con ("ty/tyseq longtycon", [Con ("tys", List.map ty args), longid id])
    | A.TyArrow (a, b, _) => con ("ty/ty -> ty", [ty a, ty b])

  (* ---- declarations ---- *)
  and decs' (ds : A.dec list) : term =
    case ds of
      [] => con ("dec/", [])
    | [d] => dec d
    | d :: rest => con ("dec/dec <;> dec", [dec d, decs' rest])

  and valbindOf (binds : (term * term) list) : term =
    case binds of
      [] => raise Fail "empty valbind"
    | [(p, e)] => con ("valbind/pat = exp <and valbind>", [p, e, none])
    | (p, e) :: rest => con ("valbind/pat = exp <and valbind>", [p, e, some (valbindOf rest)])

  (* Fig. 17: fun f p11 ... p1n = e1 | f p21 ... p2n = e2  ==>  f = fn x1 => ... => fn xn => case (x1, ..., xn) of (p11, ..., p1n) => e1 | ...
     The fn of the clauses is placed at the function's span, each clause's tuple at its first pattern (where Rune reports 4.11). *)
  and fundef (f as {name, clauses, span, ...} : A.fundef) : term * term =
    let
      val n = (case clauses of c :: _ => List.length (#pats c) | [] => 0)
      fun body ({pats, resty, body} : A.clause) = (case resty of SOME t => con ("exp/exp : ty", [exp body, ty t]) | NONE => exp body)
      fun clausePat (pats : A.pat list) = at (A.spanOfPat (List.hd pats), tuplePat (List.map pat pats))
      (* with one argument the case is the match itself (the tuple of one is its component); Rune checks the clauses as one
         matrix, which the case of the derived form is *)
      val e =
        if n = 1 then fnMatch (span, List.map (fn c => (pat (List.hd (#pats c)), body c)) clauses)
        else
          let val xs = List.tabulate (n, fn i => freshName "arg")
              val scrut = tupleExp (List.map varExp xs)
              val rules = List.map (fn c => (clausePat (#pats c), body c)) clauses
          in List.foldr (fn (x, acc) => fnMatch (span, [(varPat x, acc)])) (caseOf (span, scrut, rules)) xs end
    in (at (span, varPat name), e) end

  (* the scoped type variables of a value declaration (4.6): the explicit ones, then those occurring unguarded that are not in scope *)
  and withScope (tvs : string list, occurring : string list, sp : Source.span, f : string list -> term) : term =
    let
      val _ = (case List.find inScope tvs of SOME v => reject (sp, "explicit type variable " ^ v ^ " is already in scope") | NONE => ())
      val _ = (case dupOf tvs of SOME v => reject (sp, "duplicate type variable " ^ v) | NONE => ())
      val tvs' = tvs @ implicitTyvars (occurring, tvs)
      val saved = !scope
      val _ = scope := tvs' @ saved
      val r = f tvs' handle ex => (scope := saved; raise ex)
    in scope := saved; r end

  (* restriction 2.9.reserved over a valbind; 2.9.bindings (no identifier bound twice) is checked over the derivation,
     where identifier status is known (specexhaust.sml, duplicateBinding: a constructor in a pattern binds nothing) *)
  and checkValBinds (sp, binds : (A.pat * A.exp) list) =
    let val vars = List.concat (List.map (fn (p, _) => patVarsAst p) binds)
    in List.app (fn (v, vsp) => if List.exists (fn r => r = v) reservedVids then reject (vsp, "'" ^ v ^ "' cannot be rebound") else ()) vars end

  and dec (d : A.dec) : term = at (A.spanOfDec d, dec' d)
  and dec' (d : A.dec) : term =
    case d of
      A.DVal (tvs, binds, sp) =>
        (checkValBinds (sp, binds);
         withScope (tvs, List.concat (List.map (fn (p, e) => patTyvars p @ expTyvars e) binds), sp, fn tvs' =>
           con ("dec/val tyvarseq valbind", [tyvarseq tvs', valbindOf (List.map (fn (p, e) => (pat p, exp e)) binds)])))
    | A.DValRec (tvs, binds, sp) =>
        let
          fun isFn (A.EFn _) = true | isFn (A.ETyped (e, _, _)) = isFn e | isFn _ = false
          val _ = List.app (fn (_, e) => if isFn e then () else reject (A.spanOfExp e, "val rec right-hand side must be a function expression")) binds
          val _ = checkValBinds (sp, binds)
        in
          withScope (tvs, List.concat (List.map (fn (p, e) => patTyvars p @ expTyvars e) binds), sp, fn tvs' =>
            con ("dec/val tyvarseq valbind", [tyvarseq tvs', con ("valbind/rec valbind", [valbindOf (List.map (fn (p, e) => (pat p, exp e)) binds)])]))
        end
    | A.DFun (tvs, fs, sp) =>
        let
          val _ = List.app (fn (f : A.fundef) => if List.exists (fn r => r = #name f) reservedVids then reject (#span f, "'" ^ #name f ^ "' cannot be rebound") else ()) fs
          val _ = (case dupOf (List.map #name fs) of SOME v => reject (sp, "duplicate function name '" ^ v ^ "'") | NONE => ())
          val occ = List.concat (List.map (fn {clauses, ...} => List.concat (List.map (fn {pats, resty, body} => List.concat (List.map patTyvars pats) @ (case resty of SOME t => tyTyvars t | NONE => []) @ expTyvars body) clauses)) fs)
        in
          withScope (tvs, occ, sp, fn tvs' =>
            con ("dec/val tyvarseq valbind", [tyvarseq tvs', con ("valbind/rec valbind", [valbindOf (List.map fundef fs)])]))
        end
    | A.DType (tbs, sp) => (checkTypbinds (sp, tbs); con ("dec/type typbind", [typbind tbs]))
    | A.DDatatype (dbs, [], sp) => (checkDatbinds (sp, dbs); con ("dec/datatype datbind", [datbind dbs]))
    | A.DDatatype (dbs, tbs, sp) =>
        (* Appendix A: datatype datbind withtype typbind ==> datatype datbind' ; type typbind *)
        (checkDatbinds (sp, dbs); checkTypbinds (sp, tbs);
         (case dupOf (List.map #name dbs @ List.map #name tbs) of SOME t => reject (sp, "duplicate type constructor '" ^ t ^ "'") | NONE => ());
         con ("dec/dec <;> dec", [at (sp, con ("dec/datatype datbind", [datbind (expandWithtype (dbs, tbs))])), at (sp, con ("dec/type typbind", [typbind tbs]))]))
    | A.DDatatypeRepl (name, id, _) => con ("dec/datatype tycon = datatype longtycon", [Str name, longid id])
    | A.DAbstype (dbs, tbs, decs, sp) =>
        (* Appendix A: abstype datbind withtype typbind with dec end ==> abstype datbind' with type typbind ; dec end *)
        (checkDatbinds (sp, dbs); checkTypbinds (sp, tbs);
         let val body = (case tbs of [] => decs' decs | _ => con ("dec/dec <;> dec", [at (sp, con ("dec/type typbind", [typbind tbs])), decs' decs]))
         in con ("dec/abstype datbind with dec end", [datbind (expandWithtype (dbs, tbs)), body]) end)
    | A.DException (ebs, sp) => (checkExbinds (sp, ebs); con ("dec/exception exbind", [exbind ebs]))
    | A.DLocal (d1, d2, _) => con ("dec/local dec in dec end", [decs' d1, decs' d2])
    | A.DOpen (ids, _) => con ("dec/open longstrid ... longstridn", [Con ("seq", List.map longid ids)])
    | A.DInfix _ => con ("dec/", [])
    | A.DInfixr _ => con ("dec/", [])
    | A.DNonfix _ => con ("dec/", [])
    | A.DOverload {span, ...} => unsupported (span, "_overload")
    | A.DStructure (_, sp) => unsupported (sp, "structure declaration inside a dec")
    | A.DSignature (_, sp) => unsupported (sp, "signature declaration")
    | A.DFunctor (_, sp) => unsupported (sp, "functor declaration inside a dec")

  (* restriction 4.4.closed: the type variables of a type or datatype binding are its parameters (Rossberg's and HaMLet's
     form, reading 4.4.closed of the sml97 layer, `engine tyvarseq`) or, under reading 4.4.scoped of the Rune layer
     (`engine scoped`), a variable scoped by an enclosing value declaration as well (4.6); 2.9.tyvarseq, 2.9.reserved *)
  and checkTyvarseq (sp, tvs) = (case dupOf tvs of SOME v => reject (sp, "duplicate type variable " ^ v) | NONE => ())
  and checkClosed (sp, tvs : string list, t : A.ty) =
    List.app (fn v => if List.exists (fn w => w = v) tvs orelse (!closedScoped andalso inScope v) then () else reject (A.spanOfTy t, "unbound type variable " ^ v)) (tyTyvars t)
  (* reading 2.9.exn-tyvars of the Rune layer (`engine bound`): the type variables of an exception binding are scoped by an
     enclosing value declaration or the declaration is rejected; the book admits them (rule 20) and rule 87 rejects the
     declaration at top level *)
  and checkExbindTyvars (t : A.ty) =
    if !exnTyvarsBound then List.app (fn v => if inScope v then () else reject (A.spanOfTy t, "unbound type variable " ^ v)) (tyTyvars t) else ()
  and checkTypbinds (sp, tbs : A.typbind list) =
    (List.app (fn {tyvars, ty = t, span, ...} => (checkTyvarseq (span, tyvars); checkClosed (span, tyvars, t))) tbs;
     case dupOf (List.map #name tbs) of SOME t => reject (sp, "duplicate type constructor '" ^ t ^ "'") | NONE => ())
  and checkDatbinds (sp, dbs : A.datbind list) =
    let
      val cons = List.concat (List.map (fn {cons, ...} => List.map (fn (c, _, csp) => (c, csp)) cons) dbs)
      val _ = List.app (fn {tyvars, cons, span, ...} =>
                (checkTyvarseq (span, tyvars);
                 List.app (fn (_, SOME t, _) => checkClosed (span, tyvars, t) | _ => ()) cons)) dbs
      val _ = List.app (fn (c, csp) => if List.exists (fn r => r = c) reservedVids orelse c = "it" then reject (csp, "'" ^ c ^ "' cannot be rebound") else ()) cons
      val _ = (case dupOf (List.map #name dbs) of SOME t => reject (sp, "duplicate type constructor '" ^ t ^ "'") | NONE => ())
    in case dupOf (List.map #1 cons) of SOME c => reject (sp, "duplicate constructor '" ^ c ^ "'") | NONE => () end
  and checkExbinds (sp, ebs : A.exbind list) =
    let val names = List.map (fn A.ExnDecl (n, _, _, esp) => (n, esp) | A.ExnRepl (n, _, _, esp) => (n, esp)) ebs
        val _ = List.app (fn (n, esp) => if List.exists (fn r => r = n) reservedVids orelse n = "it" then reject (esp, "'" ^ n ^ "' cannot be rebound") else ()) names
        val _ = List.app (fn A.ExnDecl (_, SOME t, _, _) => checkExbindTyvars t | _ => ()) ebs
    in case dupOf (List.map #1 names) of SOME n => reject (sp, "duplicate exception constructor '" ^ n ^ "'") | NONE => () end

  (* the note of Appendix A: datbind' is datbind with every tyseq_i tycon_i replaced by ty_i {tyseq_i / tyvarseq_i} *)
  and expandWithtype (dbs : A.datbind list, tbs : A.typbind list) : A.datbind list =
    let
      fun substTy (pairs : (string * A.ty) list, t : A.ty) : A.ty =
        case t of
          A.TyVar (v, sp) => (case List.find (fn (w, _) => w = v) pairs of SOME (_, t') => t' | NONE => t)
        | A.TyRecord (fs, sp) => A.TyRecord (List.map (fn (l, t) => (l, substTy (pairs, t))) fs, sp)
        | A.TyTuple (ts, sp) => A.TyTuple (List.map (fn t => substTy (pairs, t)) ts, sp)
        | A.TyCon (ts, id, sp) => A.TyCon (List.map (fn t => substTy (pairs, t)) ts, id, sp)
        | A.TyArrow (a, b, sp) => A.TyArrow (substTy (pairs, a), substTy (pairs, b), sp)
      fun expand (t : A.ty) : A.ty =
        case t of
          A.TyCon (args, ([], name), sp) =>
            (case List.find (fn (tb : A.typbind) => #name tb = name) tbs of
               SOME tb => if List.length (#tyvars tb) = List.length args then expand (substTy (ListPair.zip (#tyvars tb, List.map expand args), #ty tb))
                          else reject (sp, "type " ^ name ^ " has " ^ Int.toString (List.length (#tyvars tb)) ^ " parameter(s) but got " ^ Int.toString (List.length args))
             | NONE => A.TyCon (List.map expand args, ([], name), sp))
        | A.TyCon (args, id, sp) => A.TyCon (List.map expand args, id, sp)
        | A.TyRecord (fs, sp) => A.TyRecord (List.map (fn (l, t) => (l, expand t)) fs, sp)
        | A.TyTuple (ts, sp) => A.TyTuple (List.map expand ts, sp)
        | A.TyArrow (a, b, sp) => A.TyArrow (expand a, expand b, sp)
        | _ => t
    in List.map (fn {tyvars, name, cons, span} => {tyvars = tyvars, name = name, span = span, cons = List.map (fn (c, tyopt, sp) => (c, Option.map expand tyopt, sp)) cons}) dbs end

  and typbind (tbs : A.typbind list) : term =
    case tbs of
      [] => raise Fail "empty typbind"
    | {tyvars, name, ty = t, span} :: rest =>
        at (span, con ("typbind/tyvarseq tycon = ty <and typbind>", [tyvarseq tyvars, Str name, ty t, (case rest of [] => none | _ => some (typbind rest))]))
  and datbind (dbs : A.datbind list) : term =
    case dbs of
      [] => raise Fail "empty datbind"
    | {tyvars, name, cons, span} :: rest =>
        at (span, con ("datbind/tyvarseq tycon = conbind <and datbind>",
             [tyvarseq tyvars, Str name, conbind cons, (case rest of [] => none | _ => some (datbind rest))]))
  and conbind cons =
    case cons of
      [] => raise Fail "empty conbind"
    | (c, tyopt, sp) :: rest =>
        at (sp, con ("conbind/vid <of ty> <| conbind>", [Str c, (case tyopt of SOME t => some (ty t) | NONE => none), (case rest of [] => none | _ => some (conbind rest))]))
  and exbind ebs =
    case ebs of
      [] => raise Fail "empty exbind"
    | A.ExnDecl (n, tyopt, _, sp) :: rest =>
        at (sp, con ("exbind/vid <of ty> <and exbind>", [Str n, (case tyopt of SOME t => some (ty t) | NONE => none), (case rest of [] => none | _ => some (exbind rest))]))
    | A.ExnRepl (n, id, _, sp) :: rest =>
        at (sp, con ("exbind/vid = longvid <and exbind>", [Str n, longid id, (case rest of [] => none | _ => some (exbind rest))]))

  (* ---- Section 4.6: the explicit type variables occurring unguarded in a value declaration ---- *)
  and implicitTyvars (occurring : string list, explicit : string list) : string list =
    let fun dedup ([], acc) = List.rev acc
          | dedup (x :: xs, acc) = if List.exists (fn y => y = x) acc orelse List.exists (fn y => y = x) explicit orelse inScope x then dedup (xs, acc) else dedup (xs, x :: acc)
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
    | A.EWhile (a, b, _) => expTyvars a @ expTyvars b
    | A.ECase (e, rules, _) => expTyvars e @ List.concat (List.map (fn (p, e) => patTyvars p @ expTyvars e) rules)
    | A.EFn (rules, _, _) => List.concat (List.map (fn (p, e) => patTyvars p @ expTyvars e) rules)
    | A.EPrim (_, t, _, _) => tyTyvars t
    | _ => []
  and decTyvars (d : A.dec) : string list =
    case d of
      A.DVal _ => []            (* guarded *)
    | A.DValRec _ => []
    | A.DFun _ => []
    | A.DException (ebs, _) => List.concat (List.map (fn A.ExnDecl (_, SOME t, _, _) => tyTyvars t | _ => []) ebs)
    | A.DLocal (d1, d2, _) => List.concat (List.map decTyvars d1) @ List.concat (List.map decTyvars d2)
    | A.DAbstype (_, _, ds, _) => List.concat (List.map decTyvars ds)
    | _ => []

  (* ---- Sections 6.1 and 7.1: the reduced syntax for the dynamic semantics ---- *)
  val tyWild = some (Con ("ty/_", []))     (* the dynamic rules keep a wildcard in the slot of an omitted `: ty` (the loader's reading of 6.1) *)
  val tyWildBare = Con ("ty/_", [])
  val sharingProd = "spec/spec sharing type longtycon = ... = longtyconn"
  val whereProd = "sigexp/sigexp where type tyvarseq longtycon = ty"
  fun reduce (t : term) : term =
    case t of
      Con ("exp/exp : ty", [e, _]) => reduce e
    | Con ("pat/pat : ty", [p, _]) => reduce p
    | Con ("pat/vid <: ty> as pat", [v, _, p]) => Con ("pat/vid <: ty> as pat", [v, tyWild, reduce p])
    | Con ("conbind/vid <of ty> <| conbind>", [v, _, oo]) => Con ("conbind/vid <of ty> <| conbind>", [v, none, reduce oo])
    | Con ("exbind/vid <of ty> <and exbind>", [v, _, oo]) => Con ("exbind/vid <of ty> <and exbind>", [v, none, reduce oo])
    (* 7.1: `of ty` is omitted from constructor and exception descriptions, `: ty` from value descriptions, and sharing and
       where type are omitted altogether (rules 64 and 78 have no dynamic counterpart) *)
    | Con ("valdesc/vid : ty <and valdesc>", [v, _, oo]) => Con ("valdesc/vid : ty <and valdesc>", [v, tyWildBare, reduce oo])
    | Con ("condesc/vid <of ty> <| condesc>", [v, _, oo]) => Con ("condesc/vid <of ty> <| condesc>", [v, none, reduce oo])
    | Con ("exdesc/vid <of ty> <and exdesc>", [v, _, oo]) => Con ("exdesc/vid <of ty> <and exdesc>", [v, none, reduce oo])
    | Con (c, args as [sg, _, _, _]) => if c = whereProd then reduce sg else Con (c, List.map reduce args)
    | Con (c, args as [sp, _]) => if c = sharingProd then reduce sp else Con (c, List.map reduce args)
    | Con (c, args) => Con (c, List.map reduce args)
    | _ => t

  (* ---- Chapter 3: the Modules forms, with the derived forms of Figures 18 and 19 and the restrictions of 3.5 ---- *)
  (* a `_overload kind Strid [bits | via f]` declaration of the library (Rune's extension: docs/language.md) is not a
     phrase of the grammar: the driver extends the overloading class of the kind by the type Strid.kind under reading
     E.classes (specmain.sml) *)
  datatype topdec = TopDec of term | TopStrDec of term | TopSigDec of term | TopFunBind of term
                  | TopOverload of {kind : string, strid : string list, literal : A.ovliteral, pos : int}

  (* restriction 3.5.reserved, 3.5.descriptions, 3.5.bindings *)
  fun checkReserved (names : (string * Source.span) list, withIt : bool) =
    List.app (fn (n, sp) => if List.exists (fn r => r = n) reservedVids orelse (withIt andalso n = "it") then reject (sp, "'" ^ n ^ "' cannot be rebound") else ()) names
  fun checkDupSpec (sp, what, names : string list) =
    (case dupOf names of SOME n => reject (sp, "duplicate specification of " ^ what ^ " '" ^ n ^ "'") | NONE => ())
  fun checkDupBind (sp, what, names : string list) =
    (case dupOf names of SOME n => reject (sp, "duplicate " ^ what ^ " '" ^ n ^ "' in the binding") | NONE => ())

  (* the signatures declared so far, by identifier, as their shape: the sharing of structures (Figure 19) needs the type
     constructors each structure specifies, through signature identifiers and include.  A shape is the type constructors
     specified at a level and the shapes of its substructures, strings only, so that the image of the basis keeps the
     library's signatures (image.sml). *)
  datatype shape = Shape of string list * (string * shape) list
  val sigTable : (string * shape) list ref = ref []
  val emptyShape = Shape ([], [])
  fun shapeOfSigexp (sg : A.sigexp) : shape =
    case sg of
      A.SigSig (specs, _) => shapeOfSpecs specs
    | A.SigId (n, _) => (case List.find (fn (m, _) => m = n) (!sigTable) of SOME (_, s) => s | NONE => emptyShape)
    | A.SigWhere (sg', _, _) => shapeOfSigexp sg'
  and shapeOfSpecs (specs : A.spec list) : shape =
    List.foldl (fn (sp, Shape (ts, subs)) =>
      case sp of
        A.SpecType (ds, _) => Shape (ts @ List.map #2 ds, subs)
      | A.SpecEqtype (ds, _) => Shape (ts @ List.map #2 ds, subs)
      | A.SpecDatatype (dbs, _) => Shape (ts @ List.map #name dbs, subs)
      | A.SpecDatatypeRepl (n, _, _) => Shape (ts @ [n], subs)
      | A.SpecStructure (ds, _) => Shape (ts, subs @ List.map (fn (s, sg, _) => (s, shapeOfSigexp sg)) ds)
      | A.SpecInclude (sg, _) => let val Shape (ts', subs') = shapeOfSigexp sg in Shape (ts @ ts', subs @ subs') end
      | _ => Shape (ts, subs)) emptyShape specs
  (* the type constructors a shape specifies, as paths strid1 ... stridk tycon *)
  fun tyconsOfShape (Shape (ts, subs)) : string list list =
    List.map (fn t => [t]) ts @ List.concat (List.map (fn (s, sh) => List.map (fn p => s :: p) (tyconsOfShape sh)) subs)
  (* the shape of the structure at a path *)
  fun structShape (sh : shape, path : string list) : shape =
    case path of
      [] => sh
    | s :: rest => (case sh of Shape (_, subs) => (case List.find (fn (n, _) => n = s) subs of SOME (_, sh') => structShape (sh', rest) | NONE => emptyShape))
  fun pathId (path : string list) : term = (case List.rev path of [n] => Str n | n :: rev => longid (List.rev rev, n) | [] => raise Fail "path")

  fun hasStructure (ds : A.dec list) : bool =
    List.exists (fn A.DStructure _ => true | A.DLocal (a, b, _) => hasStructure a orelse hasStructure b | A.DSignature _ => true | A.DFunctor _ => true | _ => false) ds

  fun strexp (se : A.strexp) : term =
    case se of
      A.StrStruct (ds, sp) => at (sp, con ("strexp/struct strdec end", [strdecs ds]))
    | A.StrId (id, sp) => at (sp, con ("strexp/longstrid", [longid id]))
    | A.StrAscribe (e, sg, false, sp) => at (sp, con ("strexp/strexp : sigexp", [strexp e, sigexp sg]))
    | A.StrAscribe (e, sg, true, sp) => at (sp, con ("strexp/strexp :> sigexp", [strexp e, sigexp sg]))
    | A.StrApp (f, a, _, sp) => at (sp, con ("strexp/funid ( strexp )", [Str f, strexp a]))     (* funid ( strdec ) is Rune's parser's derived form *)
    | A.StrLet (ds, e, sp) => at (sp, con ("strexp/let strdec in strexp end", [strdecs ds, strexp e]))
  and sigexp (sg : A.sigexp) : term =
    case sg of
      A.SigSig (specs, sp) => at (sp, con ("sigexp/sig spec end", [specList specs]))
    | A.SigId (n, sp) => at (sp, con ("sigexp/sigid", [Str n]))
    | A.SigWhere (sg', clauses, _) =>
        (* Figure 19: sigexp where type ... and type ... ==> sigexp where type ... where type ...; restrictions 3.5.tyvarseq and 3.5.tyvars *)
        List.foldl (fn ((tvs, id, t, csp), acc) =>
                      (checkTyvarseq (csp, tvs); checkClosed (csp, tvs, t);
                       at (csp, con (whereProd, [acc, tyvarseq tvs, longid id, ty t]))))
                   (sigexp sg') clauses
  (* a sequence of specifications: left-nested, so that a sharing specification applies to everything before it (Figure 7) *)
  and specList (specs : A.spec list) : term =
    let
      fun seq (acc, x) = (case stripPos acc of Con ("spec/", []) => x | _ => con ("spec/spec <;> spec", [acc, x]))
      fun go ([], _, acc) = acc
        | go (sp :: rest, prev, acc) =
            (case sp of
               A.SpecSharingType (ids, sp') => go (rest, prev, at (sp', con (sharingProd, [acc, Con ("seq", List.map longid ids)])))
             | A.SpecSharing (ids, sp') =>
                 (* Figure 19: spec sharing longstrid1 = ... = longstridk ==> spec sharing type longstridi.longtycon = longstridj.longtycon
                    for every longtycon specified in both (i < j), the signature identifiers resolved through sigTable *)
                 let val paths = List.map (fn (p, n) => p @ [n]) ids
                     val prevShape = shapeOfSpecs prev
                     fun tycons path = tyconsOfShape (structShape (prevShape, path))
                     fun pairs [] = []
                       | pairs (p :: ps) = List.map (fn q => (p, q)) ps @ pairs ps
                     val eqs = List.concat (List.map (fn (p, q) =>
                                 let val tq = tycons q
                                 in List.mapPartial (fn tc => if List.exists (fn x => x = tc) tq then SOME (p @ tc, q @ tc) else NONE) (tycons p) end) (pairs paths))
                 in go (rest, prev, List.foldl (fn ((a, b), acc) => at (sp', con (sharingProd, [acc, Con ("seq", [pathId a, pathId b])]))) acc eqs) end
             | _ => go (rest, prev @ [sp], seq (acc, specOne sp)))
    in go (specs, [], con ("spec/", [])) end
  and specOne (sp : A.spec) : term =
    case sp of
      A.SpecVal (ds, sp') =>
        (checkReserved (List.map (fn (n, _, s) => (n, s)) ds, false); checkDupSpec (sp', "value", List.map #1 ds);
         at (sp', con ("spec/val valdesc", [valdesc ds])))
    | A.SpecType (ds, sp') => (checkTypdescs (sp', ds); at (sp', con ("spec/type typdesc", [typdesc ds])))
    | A.SpecEqtype (ds, sp') => (checkTypdescs (sp', ds); at (sp', con ("spec/eqtype typdesc", [typdesc ds])))
    | A.SpecDatatype (dbs, sp') => (checkDatdescs (sp', dbs); at (sp', con ("spec/datatype datdesc", [datdesc dbs])))
    | A.SpecDatatypeRepl (n, id, sp') => at (sp', con ("spec/datatype tycon = datatype longtycon", [Str n, longid id]))
    | A.SpecException (ds, sp') =>
        (checkReserved (List.map (fn (n, _, s) => (n, s)) ds, true); checkDupSpec (sp', "exception", List.map #1 ds);
         at (sp', con ("spec/exception exdesc", [exdesc ds])))
    | A.SpecStructure (ds, sp') => (checkDupSpec (sp', "structure", List.map #1 ds); at (sp', con ("spec/structure strdesc", [strdesc ds])))
    | A.SpecInclude (sg, sp') => at (sp', con ("spec/include sigexp", [sigexp sg]))
    | A.SpecSharingType (_, sp') => raise Fail "sharing outside a sequence"
    | A.SpecSharing (_, sp') => raise Fail "sharing outside a sequence"
  and checkTypdescs (sp, ds : (string list * string * Source.span) list) =
    (List.app (fn (tvs, _, s) => checkTyvarseq (s, tvs)) ds; checkDupSpec (sp, "type", List.map #2 ds))
  and checkDatdescs (sp, dbs : A.datbind list) =
    let val cons = List.concat (List.map (fn {cons, ...} => List.map (fn (c, _, csp) => (c, csp)) cons) dbs)
        val _ = List.app (fn {tyvars, cons, span, ...} => (checkTyvarseq (span, tyvars); List.app (fn (_, SOME t, _) => checkClosed (span, tyvars, t) | _ => ()) cons)) dbs
        val _ = checkReserved (cons, true)
        val _ = checkDupSpec (sp, "type", List.map #name dbs)
    in case dupOf (List.map #1 cons) of SOME c => reject (sp, "duplicate constructor '" ^ c ^ "'") | NONE => () end
  and valdesc ds =
    case ds of
      [] => raise Fail "valdesc"
    | (n, t, sp) :: rest => at (sp, con ("valdesc/vid : ty <and valdesc>", [Str n, ty t, (case rest of [] => none | _ => some (valdesc rest))]))
  and typdesc ds =
    case ds of
      [] => raise Fail "typdesc"
    | (tvs, n, sp) :: rest => at (sp, con ("typdesc/tyvarseq tycon <and typdesc>", [tyvarseq tvs, Str n, (case rest of [] => none | _ => some (typdesc rest))]))
  and datdesc (dbs : A.datbind list) : term =
    case dbs of
      [] => raise Fail "datdesc"
    | {tyvars, name, cons, span} :: rest =>
        at (span, con ("datdesc/tyvarseq tycon = condesc <and datdesc>", [tyvarseq tyvars, Str name, condesc cons, (case rest of [] => none | _ => some (datdesc rest))]))
  and condesc cons =
    case cons of
      [] => raise Fail "condesc"
    | (c, tyopt, sp) :: rest =>
        at (sp, con ("condesc/vid <of ty> <| condesc>", [Str c, (case tyopt of SOME t => some (ty t) | NONE => none), (case rest of [] => none | _ => some (condesc rest))]))
  and exdesc ds =
    case ds of
      [] => raise Fail "exdesc"
    | (n, tyopt, sp) :: rest =>
        at (sp, con ("exdesc/vid <of ty> <and exdesc>", [Str n, (case tyopt of SOME t => some (ty t) | NONE => none), (case rest of [] => none | _ => some (exdesc rest))]))
  and strdesc ds =
    case ds of
      [] => raise Fail "strdesc"
    | (n, sg, sp) :: rest => at (sp, con ("strdesc/strid : sigexp <and strdesc>", [Str n, sigexp sg, (case rest of [] => none | _ => some (strdesc rest))]))
  and strdecs (ds : A.dec list) : term =
    case ds of
      [] => con ("strdec/", [])
    | [d] => strdec d
    | d :: rest => con ("strdec/strdec <;> strdec", [strdec d, strdecs rest])
  and strdec (d : A.dec) : term =
    case d of
      A.DStructure (bs, sp) => (checkDupBind (sp, "structure", List.map #name bs); at (sp, con ("strdec/structure strbind", [strbind bs])))
    | A.DSignature (_, sp) => unsupported (sp, "signature declaration inside a structure (not Standard ML)")
    | A.DFunctor (_, sp) => unsupported (sp, "functor declaration inside a structure (not Standard ML)")
    | A.DLocal (d1, d2, sp) =>
        if hasStructure (d1 @ d2) then at (sp, con ("strdec/local strdec in strdec end", [strdecs d1, strdecs d2]))
        else at (sp, con ("strdec/dec", [dec d]))
    | _ => at (A.spanOfDec d, con ("strdec/dec", [dec d]))
  and strbind (bs : A.strbind list) =
    case bs of
      [] => raise Fail "empty strbind"
    | {name, strexp = se, span} :: rest => at (span, con ("strbind/strid = strexp <and strbind>", [Str name, strexp se, (case rest of [] => none | _ => some (strbind rest))]))
  and sigbind (bs : A.sigbind list) =
    case bs of
      [] => raise Fail "empty sigbind"
    | {name, sigexp = sg, span} :: rest => at (span, con ("sigbind/sigid = sigexp <and sigbind>", [Str name, sigexp sg, (case rest of [] => none | _ => some (sigbind rest))]))
  and funbind (bs : A.funbind list) =
    case bs of
      [] => raise Fail "empty funbind"
    | ({name, param, paramSig, body, span} : A.funbind) :: rest =>
        let val (strid, sg, body') =
              (case param of
                 SOME p => (p, sigexp paramSig, strexp body)
               | NONE =>
                   (* Figure 18: funid ( spec ) <: sigexp> = strexp ==> funid ( strid : sig spec end ) = let open strid in strexp <: sigexp> end,
                      strid new; Rune's parser has put the result ascription on the body already *)
                   let val x = freshName "%arg"
                       val ssp = A.spanOfSigexp paramSig
                       val openX = at (ssp, con ("strdec/dec", [at (ssp, con ("dec/open longstrid ... longstridn", [Con ("seq", [Str x])]))]))
                   in (x, sigexp paramSig, at (A.spanOfStrexp body, con ("strexp/let strdec in strexp end", [openX, strexp body]))) end)
        in at (span, con ("funbind/funid ( strid : sigexp ) = strexp <and funbind>", [Str name, Str strid, sg, body', (case rest of [] => none | _ => some (funbind rest))])) end

  fun topdec (d : A.dec) : topdec =
    (scope := [];
     case d of
       A.DStructure _ => TopStrDec (strdec d)
     | A.DFunctor (bs, sp) => (checkDupBind (sp, "functor", List.map #name bs); TopFunBind (funbind bs))
     | A.DSignature (bs, sp) =>
         let val _ = checkDupBind (sp, "signature", List.map #name bs)
             val t = at (sp, con ("sigdec/signature sigbind", [sigbind bs]))
             (* the bindings of one declaration do not see each other (rule 67): the table is extended afterwards *)
             val _ = List.app (fn {name, sigexp = sg, ...} => sigTable := (name, shapeOfSigexp sg) :: !sigTable) bs
         in TopSigDec t end
     | A.DOverload {kind, strid, literal, span} => TopOverload {kind = kind, strid = strid, literal = literal, pos = #start span}
     | A.DLocal (d1, d2, _) => if hasStructure (d1 @ d2) then TopStrDec (strdec d) else TopDec (dec d)
     | _ => TopDec (dec d))
end
