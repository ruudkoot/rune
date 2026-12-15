(* Implements: HS_DUMP *)
structure HsDump :> HS_DUMP =
struct
  structure A = HsAst

  val spans = ref false
  val out : string list ref = ref []
  val depth = ref 0

  fun spanText ({span = {start, stop, file}, ...} : A.ann) =
    if !spans andalso file <> "" then " @" ^ Int.toString start ^ "-" ^ Int.toString stop else ""

  (* a node's line, and the nodes below it *)
  fun line (a : A.ann, text : string, below : unit -> unit) =
    (out := "\n" :: spanText a :: text :: CharVector.tabulate (2 * !depth, fn _ => #" ") :: !out;
     depth := !depth + 1;
     below ();
     depth := !depth - 1)

  fun leafLine (a, text) = line (a, text, fn () => ())
  fun group (label, f, xs) = line (A.noAnn, label, fn () => List.app f xs)
  fun opt (label, f, x) = case x of NONE => () | SOME y => line (A.noAnn, label, fn () => f y)

  fun nameText (A.Name (_, q)) = A.nameText q

  fun overlapText A.Overlappable = "{-# OVERLAPPABLE #-}"
    | overlapText A.Overlapping = "{-# OVERLAPPING #-}"
    | overlapText A.Overlaps = "{-# OVERLAPS #-}"
    | overlapText A.Incoherent = "{-# INCOHERENT #-}"
  fun name label (n as A.Name (a, _)) = leafLine (a, label ^ " " ^ nameText n)

  fun litText l =
    case l of
      A.LInt (_, s) => "LInt " ^ s
    | A.LFloat s => "LFloat " ^ s
    | A.LChar (_, s) => "LChar " ^ s
    | A.LString (_, s) => "LString " ^ s

  fun lit (A.Lit (a, l)) = leafLine (a, litText l)

  fun qop (A.VarOp n) = name "VarOp" n
    | qop (A.ConOp n) = name "ConOp" n

  (* a kind as KindSignatures writes it *)
  fun kindText (A.K (_, x)) =
    case x of
      A.KStar => "*"
    | A.KFun (k1, k2) => kindText k1 ^ " -> " ^ kindText k2
    | A.KParen k => "(" ^ kindText k ^ ")"
    | A.KCon n => nameText n

  fun ty (A.T (a, x)) =
    case x of
      A.TVar v => leafLine (a, "TVar " ^ nameText v)
    | A.TCon c => leafLine (a, "TCon " ^ nameText c)
    | A.TApp (f, b) => line (a, "TApp", fn () => (ty f; ty b))
    | A.TFun (f, b) => line (a, "TFun", fn () => (ty f; ty b))
    | A.TList t => line (a, "TList", fn () => ty t)
    | A.TTuple ts => line (a, "TTuple", fn () => List.app ty ts)
    | A.TParen t => line (a, "TParen", fn () => ty t)
    | A.TSig (t, k) => line (a, "TSig " ^ kindText k, fn () => ty t)
    | A.TForall (bs, c, t) =>
        line (a, "TForall " ^ String.concatWith " " (List.map nameText bs), fn () => (context c; ty t))
    | A.TSeq items => line (a, "TSeq", fn () => List.app (fn A.TA t => ty t | A.TO q => qop q) items)

  and context c = opt ("context", ty, c)

  fun pat (A.P (a, x)) =
    case x of
      A.PVar v => leafLine (a, "PVar " ^ nameText v)
    | A.PWild => leafLine (a, "PWild")
    | A.PLit l => line (a, "PLit", fn () => lit l)
    | A.PNegLit l => line (a, "PNegLit", fn () => lit l)
    | A.PCon (c, ps) => line (a, "PCon " ^ nameText c, fn () => List.app pat ps)
    | A.PRec (c, fs) => line (a, "PRec " ^ nameText c, fn () => List.app (fn (f, p) => line (A.noAnn, "field " ^ nameText f, fn () => pat p)) fs)
    | A.PTuple ps => line (a, "PTuple", fn () => List.app pat ps)
    | A.PList ps => line (a, "PList", fn () => List.app pat ps)
    | A.PParen p => line (a, "PParen", fn () => pat p)
    | A.PAs (v, p) => line (a, "PAs " ^ nameText v, fn () => pat p)
    | A.PLazy p => line (a, "PLazy", fn () => pat p)
    | A.PBang p => line (a, "PBang", fn () => pat p)
    | A.PNPlusK (v, k) => line (a, "PNPlusK " ^ nameText v, fn () => lit k)
    | A.PSeq items => line (a, "PSeq", fn () => List.app (fn A.PA p => pat p | A.PO q => qop q) items)
    | A.PJux ps => line (a, "PJux", fn () => List.app pat ps)
    | A.PPun => leafLine (a, "PPun")
    | A.PRecWild => leafLine (a, "PRecWild")
    | A.PSig (p, t) => line (a, "PSig", fn () => (pat p; ty t))
    | A.PView (e, p) => line (a, "PView", fn () => (exp e; pat p))
    | A.POr ps => line (a, "POr", fn () => List.app pat ps)

  and exp (A.E (a, x)) =
    case x of
      A.EVar v => leafLine (a, "EVar " ^ nameText v)
    | A.ECon c => leafLine (a, "ECon " ^ nameText c)
    | A.ELit l => line (a, "ELit", fn () => lit l)
    | A.EApp (f, b) => line (a, "EApp", fn () => (exp f; exp b))
    | A.ESeq items =>
        line (a, "ESeq", fn () => List.app (fn A.EA e => exp e | A.EO q => qop q | A.ENeg => leafLine (A.noAnn, "ENeg")) items)
    | A.ELam (ps, b) => line (a, "ELam", fn () => (group ("patterns", pat, ps); exp b))
    | A.ELet (ds, b) => line (a, "ELet", fn () => (group ("decls", decl, ds); exp b))
    | A.EIf (c, t, e) => line (a, "EIf", fn () => (exp c; exp t; exp e))
    | A.ECase (e, alts) => line (a, "ECase", fn () => (exp e; List.app alt alts))
    | A.EDo ss => line (a, "EDo", fn () => List.app stmt ss)
    | A.ETuple es => line (a, "ETuple", fn () => List.app exp es)
    | A.EParen e => line (a, "EParen", fn () => exp e)
    | A.EList es => line (a, "EList", fn () => List.app exp es)
    | A.EEnum (f, t, u) =>
        line (a, "EEnum", fn () => (exp f; opt ("then", exp, t); opt ("to", exp, u)))
    | A.EComp (e, qs) => line (a, "EComp", fn () => (exp e; List.app stmt qs))
    | A.ELeftSec (e, q) => line (a, "ELeftSec", fn () => (exp e; qop q))
    | A.ERightSec (q, e) => line (a, "ERightSec", fn () => (qop q; exp e))
    | A.ERecCon (c, fs) => line (a, "ERecCon " ^ nameText c, fn () => fields fs)
    | A.ERecUpd (e, fs) => line (a, "ERecUpd", fn () => (exp e; fields fs))
    | A.ESig (e, c, t) => line (a, "ESig", fn () => (exp e; context c; ty t))
    | A.ELamCase alts => line (a, "ELamCase", fn () => List.app alt alts)
    | A.ELamCases alts => line (a, "ELamCases", fn () => List.app alt alts)
    | A.ETupleSec cs =>
        line (a, "ETupleSec", fn () => List.app (fn SOME e => exp e | NONE => leafLine (A.noAnn, "missing")) cs)
    | A.EParComp (e, bs) =>
        line (a, "EParComp", fn () => (exp e; List.app (fn qs => line (A.noAnn, "branch", fn () => List.app stmt qs)) bs))
    | A.EPostfixSec (e, q) => line (a, "EPostfixSec", fn () => (exp e; qop q))
    | A.EPrefixNeg e => line (a, "EPrefixNeg", fn () => exp e)
    | A.EPun => leafLine (a, "EPun")
    | A.ERecWild => leafLine (a, "ERecWild")
    | A.ETyApp (e, t) => line (a, "ETyApp", fn () => (exp e; case t of SOME t => ty t | NONE => leafLine (A.noAnn, "wildcard")))
    | A.EMultiIf gs => line (a, "EMultiIf", fn () => List.app guard gs)
    | A.EQualDo (q, ss) => line (a, "EQualDo " ^ q, fn () => List.app stmt ss)

  and guard (A.Guard (ga, [A.S (_, A.SExp g)], e)) = line (ga, "Guard", fn () => (exp g; exp e))
    (* a guard of qualifiers (2010's 3.13): each a statement *)
    | guard (A.Guard (ga, qs, e)) = line (ga, "Guard", fn () => (List.app stmt qs; exp e))

  and fields fs = List.app (fn (f, e) => line (A.noAnn, "field " ^ nameText f, fn () => exp e)) fs

  and stmt (A.S (a, x)) =
    case x of
      A.SBind (p, e) => line (a, "SBind", fn () => (pat p; exp e))
    | A.SLet ds => line (a, "SLet", fn () => List.app decl ds)
    | A.SExp e => line (a, "SExp", fn () => exp e)

  and alt (A.Alt (a, p, r)) = line (a, "Alt", fn () => (pat p; rhs r))

  and rhs (A.Rhs (a, x)) =
    case x of
      A.Plain (e, w) => line (a, "Plain", fn () => (exp e; opt ("where", fn ds => List.app decl ds, w)))
    | A.Guarded (gs, w) =>
        line (a, "Guarded", fn () =>
          (List.app guard gs;
           opt ("where", fn ds => List.app decl ds, w)))

  and funlhs (A.F (a, x)) =
    case x of
      A.FPrefix (f, ps) => line (a, "FPrefix " ^ nameText f, fn () => List.app pat ps)
    | A.FInfix (l, q, r) => line (a, "FInfix", fn () => (pat l; qop q; pat r))
    | A.FParen (l, ps) => line (a, "FParen", fn () => (funlhs l; List.app pat ps))

  and strict (m, t) =
    case m of
      A.Strict => line (A.noAnn, "strict", fn () => ty t)
    | A.Lazy => line (A.noAnn, "lazy", fn () => ty t)
    | A.Unmarked => ty t

  and constr (A.C (a, x)) =
    case x of
      A.CPlain (c, args) => line (a, "CPlain " ^ nameText c, fn () => List.app strict args)
    | A.CInfix (l, c, r) => line (a, "CInfix " ^ nameText c, fn () => (strict l; strict r))
    | A.CRec (c, fs) =>
        line (a, "CRec " ^ nameText c, fn () =>
          List.app (fn A.Field (fa, vs, b, t) =>
                      line (fa, "Field " ^ String.concatWith " " (List.map nameText vs), fn () => strict (b, t))) fs)
    | A.CEx (vs, cx, k) => line (a, "CEx " ^ String.concatWith " " (List.map nameText vs), fn () => (context cx; constr k))

  and strategyText NONE = ""
    | strategyText (SOME A.Stock) = " stock"
    | strategyText (SOME A.Anyclass) = " anyclass"
    | strategyText (SOME A.Newtype) = " newtype"
    | strategyText (SOME (A.Via _)) = " via"

  (* a via strategy's type, its line's child *)
  and viaType (SOME (A.Via t)) = ty t
    | viaType _ = ()

  (* a clause's classes by name; the types a class is given before the
     data type (MultiParamTypeClasses), and a via strategy's, its children *)
  and deriving ds =
    List.app (fn A.Deriv (a, st, paren, cs) =>
                let
                  val text = "Deriv" ^ strategyText st ^ (if paren then " (" else " ") ^
                             String.concatWith " " (List.map (nameText o #1) cs) ^ (if paren then ")" else "")
                  val args = List.concat (List.map #2 cs)
                in
                  case (st, args) of
                    (SOME (A.Via _), _) => line (a, text, fn () => (List.app ty args; viaType st))
                  | (_, _ :: _) => line (a, text, fn () => List.app ty args)
                  | _ => leafLine (a, text)
                end) ds

  (* a declaration's head: a bare binder by its name, as before kinds; one
     with KindSignatures' kind in its parentheses *)
  and simple (c, vs) = String.concatWith " " (nameText c :: List.map binderText vs)

  and binderText (A.Bare v) = nameText v
    | binderText (A.Kinded (_, v, k)) = "(" ^ nameText v ^ " :: " ^ kindText k ^ ")"

  and decl (A.D (a, x)) =
    case x of
      A.DSig (vs, c, t) => line (a, "DSig " ^ String.concatWith " " (List.map nameText vs), fn () => (context c; ty t))
    | A.DDefaultSig (vs, c, t) => line (a, "DDefaultSig " ^ String.concatWith " " (List.map nameText vs), fn () => (context c; ty t))
    | A.DFixity (f, p, ops) =>
        line (a, (case f of A.Infix => "DFixity infix" | A.Infixl => "DFixity infixl" | A.Infixr => "DFixity infixr"),
              fn () => (opt ("precedence", lit, p); List.app qop ops))
    | A.DFun (l, r) => line (a, "DFun", fn () => (funlhs l; rhs r))
    | A.DPat (p, r) => line (a, "DPat", fn () => (pat p; rhs r))
    | A.DType (c, vs, t) => line (a, "DType " ^ simple (c, vs), fn () => ty t)
    | A.DKindSig (cs, k) => leafLine (a, "DKindSig " ^ String.concatWith ", " (List.map nameText cs) ^ " :: " ^ kindText k)
    | A.DData (cx, c, vs, cs, d) =>
        line (a, "DData " ^ simple (c, vs), fn () => (context cx; List.app constr cs; deriving d))
    | A.DNewtype (cx, c, vs, k, d) =>
        line (a, "DNewtype " ^ simple (c, vs), fn () => (context cx; constr k; deriving d))
    | A.DClass (cx, c, (vs, fds), b) =>
        line (a, "DClass " ^ simple (c, vs) ^
                 String.concat (List.map (fn A.FunDep (l, r) => " | " ^ String.concatWith " " (List.map nameText l) ^ " -> " ^
                                                                 String.concatWith " " (List.map nameText r)) fds),
              fn () => (context cx; opt ("where", fn ds => List.app decl ds, b)))
    | A.DInstance (ov, cx, c, ts, b) =>
        line (a, "DInstance " ^ (case ov of SOME x => overlapText x ^ " " | NONE => "") ^ nameText c,
              fn () => (context cx; List.app ty ts; opt ("where", fn ds => List.app decl ds, b)))
    | A.DDefault ts => line (a, "DDefault", fn () => List.app ty ts)
    | A.DForeign {export, callconv, safety, entity, var = v, ty = t} =>
        line (a, "DForeign " ^ (if export then "export " else "import ") ^ nameText callconv ^
                 (case safety of SOME n => " " ^ nameText n | NONE => "") ^ " " ^ nameText v,
              fn () => (opt ("entity", lit, entity); ty t))
    | A.DDeriving (st, cx, c, us, t) =>
        line (a, "DDeriving" ^ strategyText st ^ " " ^ nameText c, fn () => (viaType st; context cx; List.app ty us; ty t))

  fun entity (A.Ent (a, x)) =
    case x of
      A.EntVar v => leafLine (a, "EntVar " ^ nameText v)
    | A.EntType (c, NONE) => leafLine (a, "EntType " ^ nameText c)
    | A.EntType (c, SOME A.SubAll) => leafLine (a, "EntType " ^ nameText c ^ " (..)")
    | A.EntType (c, SOME (A.SubList ns)) =>
        leafLine (a, "EntType " ^ nameText c ^ " (" ^ String.concatWith ", " (List.map nameText ns) ^ ")")
    | A.EntModule m => leafLine (a, "EntModule " ^ nameText m)

  fun import (A.Import (a, {qualified, module = m, as_, hiding, spec})) =
    line (a, "Import" ^ (if qualified then " qualified " else " ") ^ nameText m ^
             (case as_ of SOME n => " as " ^ nameText n | NONE => "") ^ (if hiding then " hiding" else ""),
          fn () => opt ("entities", fn es => List.app entity es, spec))

  fun module' (A.Module (a, {name = n, exports, imports, decls})) =
    line (a, "Module" ^ (case n of SOME m => " " ^ nameText m | NONE => ""),
          fn () => (opt ("exports", fn es => List.app entity es, exports);
                    List.app import imports;
                    List.app decl decls))

  fun run (f, x, {spans = s}) =
    (spans := s; out := []; depth := 0;
     f x;
     String.concat (List.rev (!out)) before out := [])

  fun module opts m = run (module', m, opts)
  fun exp' opts e = run (exp, e, opts)
  val exp = exp'
end
