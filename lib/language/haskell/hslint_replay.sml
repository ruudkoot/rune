(* HsLint's replay of Faxen's rules (the haskell98 roadmap's M16, D54;
   Faxen 2002, A Static Semantics for Haskell) on the program and the
   checker's evidence records (D31): each record held to the rule that
   makes it, a breach refused as `[RULE] ...`, the rule's name his.

   - [bindg]: Rule 1 by his bindg with Definition 2 (MonoRes, p 338): a
     group of bindings that is not unrestricted abstracts over no
     dictionary. His Definition 2 reads a simple pattern binding as a
     single variable; it is amended to 4.5.5's, guards allowed and `(x)`
     and `~x` not simple (R18, D32), as his deviations of 2.2, 4.2 and 4.3
     are. By the module (the haskell2010 roadmap's M27): only where it has
     the restriction; and where it has MonoLocalBinds, a local group that
     names a variable of an argument, a lambda, a case alternative, a
     generator or a statement abstracts over nothing (GHC's NoGen; the
     closedness through let-bound variables is HsLint's inference's).
   - [dict tuple], [dict var], [dict inst], [dict super] (his fig. 28):
     every dictionary a record holds proves the predicate its place wants:
     a use's, one for each predicate of its variable's context at the
     types it is used at; a construct's, one for each class its
     translation names; a parameter of an enclosing abstraction of that
     predicate; an instance's dictionary function at its head's types, of
     its context's dictionaries; a superclass's from a dictionary of a
     subclass. Where the rules admit two (`dict inst` against `dict
     super`, 10.2.2), the record's choice is read, not derived.
   - [super]: an instance's superclasses' dictionaries are one for each of
     its class's direct superclasses, in their order (a superclass path).
   - [method]: an instance's method is bound at its class's type for the
     method at the instance.
   - [slot]: a class's methods are, in the checker's classes, in its
     declaration's order: the slots of its dictionary (D31's layout, which
     M15 builds), which no type shows.
   - [scc], rhc's own: his rules are per module, and recursive modules
     have none of his (1.3); a group of bindings across a cycle's modules
     is one bindG, whose binders share one context, and a variable
     defaulted where each module's `default` holds (D30) is defaulted by
     the module its predicates arose in.

   The classes, instances and superclasses replay reads are HsLint's own
   (HsLintEnv, HsLintClasses); of the checker it reads the records and the
   types of the values its uses instantiate (`HsInfer.valueScheme`), which
   say what a use's types are in order. A derived instance's methods,
   which HsDerive makes as the tree a user would write (M14), are read as
   any instance's (D54); his rules have none for deriving (1.3), so a
   derived instance's context is HsLint's own, the least the second
   inference finds by 10.1's fixpoint, and [dict inst] holds the
   checker's dictionaries to it.

   RHC_HSLINT_FAULT=RULE reads the first record RULE checks corrupted, so
   that RULE, and no other, refuses it. *)
structure HsLintReplay =
struct
  structure A = HsAst
  structure T = HsLintTypes
  structure C = HsLintClasses
  structure E = HsLintEnv
  structure M = StringMap
  structure H = HsTypes
  structure V = HsEvidence

  fun breach (span, rule, msg) = raise T.Refuse (span, "[" ^ rule ^ "] " ^ msg)

  val fault = ref ""
  fun faulty rule = if !fault = rule then (fault := ""; true) else false

  (* ---- the checker's types as HsLint's ---- *)

  val idOfKey = E.idOfKey

  (* M22: an instance's identity of the checker's that is found by
     matching, `CLS@{HEAD}` (HsClasses.flexId) *)
  fun isFlex (inst : string) =
    case CharVector.findi (fn (_, ch) => ch = #"@") inst of
      SOME (i, _) => i + 1 < size inst andalso String.sub (inst, i + 1) = #"{"
    | NONE => false

  (* M22: a superclass's name in a dictionary of a class of another form
     than Haskell 98's, `KEY/i` (HsClasses.superTag): the key and `i` *)
  fun splitTag (super : string) =
    let
      val n = size super
      fun digitsFrom i = i < n andalso CharVector.all Char.isDigit (String.extract (super, i, NONE))
      fun go i = if i < 0 then NONE
                 else if String.sub (super, i) = #"/" then (if digitsFrom (i + 1) then SOME i else NONE)
                 else if Char.isDigit (String.sub (super, i)) then go (i - 1)
                 else NONE
    in
      case go (n - 1) of
        SOME i => Option.map (fn k => (String.substring (super, 0, i), k)) (Int.fromString (String.extract (super, i + 1, NONE)))
      | NONE => NONE
    end

  (* a rigid variable's name, unique to the program: the checker's names
     carry their numbers already *)
  fun rigidName ({id, name} : H.rigid) =
    if id < 0 then name ^ "_f" ^ Int.toString (~ id)   (* M26: a polytype's bound variable *)
    else if String.isSuffix ("_" ^ Int.toString id) name then name else name ^ "_" ^ Int.toString id

  (* a rigid variable as a constant of its own *)
  fun rigid n = T.TCon {id = {qual = "'", name = n}, kind = T.Star}

  fun conv (t : H.ty) : T.ty =
    case t of
      H.TCon k => let val q = idOfKey k in T.TCon {id = q, kind = getOpt (E.tyconKind q, T.Star)} end
    | H.TAp (a, b) => T.TAp (conv a, conv b)
    | H.TRigid r => rigid (rigidName r)
    | H.TGen i => T.TGen i
    | H.TMeta m => (case !m of H.Link t' => conv t' | H.Free {id, ...} => rigid ("?" ^ Int.toString id))
    (* M26: a polytype, its bound variables constants of their own *)
    | H.TForall (vs, ps, b) =>
        T.TForall (List.map (fn (r, k) => {id = {qual = "'", name = rigidName r}, kind = convKind k}) vs,
                   List.map (fn {cls, tys} => (idOfKey cls, List.map conv tys)) ps, conv b)

  and convKind k =
    case H.kindRepr k of
      H.KFun (a, b) => T.KFun (convKind a, convKind b)
    | _ => T.Star

  fun convPred ({cls, tys} : H.pred) = T.IsIn (idOfKey cls, List.map conv tys)

  (* the checker's type with a scheme's named variables replaced *)
  fun substNamed (vars : string list, tys : H.ty list) (t : H.ty) : H.ty =
    case t of
      H.TRigid r =>
        let
          fun find ([], _) = t
            | find (v :: vs, u :: us) = if v = rigidName r orelse v = #name r then u else find (vs, us)
            | find (_ :: _, []) = t
        in
          find (vars, tys)
        end
    | H.TAp (a, b) => H.TAp (substNamed (vars, tys) a, substNamed (vars, tys) b)
    | H.TMeta m => (case !m of H.Link t' => substNamed (vars, tys) t' | _ => t)
    | _ => t

  (* ---- the source: names, literals, binders and groups, by span ---- *)

  fun spanKey ({file, start, stop} : HsSource.span) = file ^ ":" ^ Int.toString start ^ "-" ^ Int.toString stop

  (* the span of a node's key, `FILE:START-STOP` *)
  fun spanOfKey k =
    let
      fun lastColon i = if i < 0 then NONE else if String.sub (k, i) = #":" then SOME i else lastColon (i - 1)
    in
      case lastColon (size k - 1) of
        SOME i =>
          (case String.fields (fn c => c = #"-") (String.extract (k, i + 1, NONE)) of
             [a, b] => {file = String.substring (k, 0, i), start = getOpt (Int.fromString a, 0),
                        stop = getOpt (Int.fromString b, 0)}
           | _ => HsSource.noSpan)
      | NONE => HsSource.noSpan
    end

  type source = {names : A.qname M.map ref, lits : string M.map ref, binders : HsSource.span M.map ref,
                 args : unit M.map ref, decls : (string * A.decl list) list ref,
                 instances : (HsSource.span * string * A.decl list) list ref}

  fun nameSpan (A.Name ({span, ...}, _)) = span
  fun nameOf (A.Name (_, q)) = q

  (* `walkDecls (mid, decls, src)`: the names, literals, binders and lists
     of declarations of `decls`, of the module `mid` *)
  fun walkDecls (mid, decls, src : source) =
    let
      fun name n = #names src := M.insert (!(#names src), spanKey (nameSpan n), nameOf n)
      (* a local's name is unique in its module alone: keyed by its file;
         one an argument's pattern binds (`inArg`) also in `args` (M27) *)
      val inArg = ref false
      fun binder n =
        let val k = #file (nameSpan n) ^ " " ^ T.idKey (nameOf n)
        in
          name n; #binders src := M.insert (!(#binders src), k, nameSpan n);
          if !inArg then #args src := M.insert (!(#args src), k, ()) else ()
        end
      (* a literal's class, which its translation names: a string's
         IsString, where it has a record (OverloadedStrings, M22c) *)
      fun lit (span, A.Lit ({span = s, ...}, l)) =
        let val cls = case l of A.LFloat _ => "Fractional" | A.LString _ => "IsString" | _ => "Num"
        in #lits src := M.insert (M.insert (!(#lits src), spanKey span, cls), spanKey s, cls) end
      fun pat (A.P ({span, ...}, x)) =
        case x of
          A.PVar n => binder n
        | A.PLit l => lit (span, l)
        | A.PNegLit l => lit (span, l)
        | A.PCon (c, ps) => (name c; List.app pat ps)
        | A.PRec (c, fs) => (name c; List.app (fn (f, p) => (name f; pat p)) fs)
        | A.PTuple ps => List.app pat ps
        | A.PList ps => List.app pat ps
        | A.PParen p => pat p
        | A.PAs (n, p) => (binder n; pat p)
        | A.PLazy p => pat p
        | A.PBang p => pat p
        | A.PNPlusK (n, l) => (binder n; lit (span, l))
        | A.PSeq items => List.app (fn A.PA p => pat p | A.PO (A.ConOp c) => name c | A.PO (A.VarOp v) => name v) items
        | A.PSig (p, _) => pat p
        | A.PView (e, p) => (let val arg = !inArg in inArg := false; exp e; inArg := arg end; pat p)
        | A.POr ps => List.app pat ps
        | _ => ()
      and qop (A.VarOp n) = name n
        | qop (A.ConOp n) = name n
      (* patterns of arguments, lambdas, alternatives, generators and
         statements, which bind no expression inside (a view's expression,
         ViewPatterns, is walked with `inArg` off) *)
      and argPat p = (inArg := true; pat p; inArg := false)
      and exp (A.E ({span, ...}, x)) =
        case x of
          A.EVar n => name n
        | A.ECon n => name n
        | A.ELit l => lit (span, l)
        | A.EApp (f, a) => (exp f; exp a)
        | A.ESeq items => List.app (fn A.EA e => exp e | A.EO q => qop q | A.ENeg => ()) items
        | A.ELam (ps, b) => (List.app argPat ps; exp b)
        | A.ELet (ds, b) => (locals ds; exp b)
        | A.EIf (a, b, c) => (exp a; exp b; exp c)
        | A.ECase (e, alts) => (exp e; List.app (fn A.Alt (_, p, r) => (argPat p; rhs r)) alts)
        | A.EDo ss => stmts ss
        | A.ETuple es => List.app exp es
        | A.EParen e => exp e
        | A.EList es => List.app exp es
        | A.EEnum (a, b, c) => (exp a; Option.app exp b; Option.app exp c)
        | A.EComp (e, ss) => (stmts ss; exp e)
        | A.ELeftSec (e, q) => (exp e; qop q)
        | A.ERightSec (q, e) => (qop q; exp e)
        | A.ERecCon (c, fs) => (name c; List.app (fn (f, e) => (name f; exp e)) fs)
        | A.ERecUpd (e, fs) => (exp e; List.app (fn (f, e) => (name f; exp e)) fs)
        | A.ESig (e, _, _) => exp e
        | A.ETyApp (e, _) => exp e
        | _ => raise Fail "HsLintReplay: an extension's form, which the renamer rewrites (HsRename)"
      and stmts ss =
        List.app (fn A.S (_, s) => case s of A.SBind (p, e) => (exp e; argPat p) | A.SLet ds => locals ds | A.SExp e => exp e) ss
      and rhs (A.Rhs (_, x)) =
        case x of
          A.Plain (e, w) => (Option.app locals w; exp e)
        | A.Guarded (gs, w) => (Option.app locals w; List.app (fn A.Guard (_, qs, e) => (stmts qs; exp e)) gs)
      and decl (A.D (_, x)) =
        case x of
          A.DFun (A.F (_, l), r) => (lhs l; rhs r)
        | A.DPat (p, r) => (pat p; rhs r)
        | A.DClass (_, _, _, SOME body) => List.app decl body
        | A.DInstance (_, _, _, _, SOME body) => List.app decl body
        | _ => ()
      and lhs l =
        case l of
          A.FPrefix (f, ps) => (binder f; List.app argPat ps)
        | A.FInfix (p1, A.VarOp f, p2) => (binder f; argPat p1; argPat p2)
        | A.FInfix (p1, A.ConOp f, p2) => (binder f; argPat p1; argPat p2)
        | A.FParen (A.F (_, l'), ps) => (lhs l'; List.app argPat ps)
      and locals ds = (#decls src := (mid, ds) :: !(#decls src); List.app decl ds)
    in
      List.app decl decls
    end

  fun walk (mid, A.Module (_, {decls, ...}), src : source) =
    (#decls src := (mid, decls) :: !(#decls src);
     walkDecls (mid, decls, src);
     List.app (fn A.D ({span, ...}, A.DInstance (_, _, c, _, body)) =>
                    #instances src := (span, #name (nameOf c), getOpt (body, [])) :: !(#instances src)
                | _ => ())
       decls)

  (* the span of a binder's first name in a list of declarations *)
  fun firstBinder (decls : A.decl list, id : T.id) : HsSource.span option =
    let
      fun funName (A.F (_, x)) =
        case x of
          A.FPrefix (v, _) => SOME v
        | A.FInfix (_, A.VarOp v, _) => SOME v
        | A.FInfix (_, A.ConOp v, _) => SOME v
        | A.FParen (l, _) => funName l
      fun inPat (A.P (_, x)) =
        case x of
          A.PVar n => if T.idEq (nameOf n, id) then SOME (nameSpan n) else NONE
        | A.PCon (_, ps) => first ps
        | A.PRec (_, fs) => first (List.map #2 fs)
        | A.PTuple ps => first ps
        | A.PList ps => first ps
        | A.PParen p => inPat p
        | A.PAs (n, p) => if T.idEq (nameOf n, id) then SOME (nameSpan n) else inPat p
        | A.PLazy p => inPat p
        | A.PBang p => inPat p
        | A.PView (_, p) => inPat p
        | A.PSeq items => first (List.mapPartial (fn A.PA p => SOME p | _ => NONE) items)
        | A.PSig (p, _) => inPat p
        | _ => NONE
      and first [] = NONE
        | first (p :: ps) = case inPat p of SOME s => SOME s | NONE => first ps
      fun go [] = NONE
        | go (A.D (_, x) :: rest) =
            case x of
              A.DFun (f, _) => (case funName f of
                                  SOME n => if T.idEq (nameOf n, id) then SOME (nameSpan n) else go rest
                                | NONE => go rest)
            | A.DPat (p, _) => (case inPat p of SOME s => SOME s | NONE => go rest)
            | _ => go rest
    in
      go decls
    end

  (* ---- the rules ---- *)

  val rules =
    [("bindg", "a restricted group abstracts over no dictionary (Rule 1; Faxen 2002, bindg and Definition 2, p 338), " ^
               "and a local group of MonoLocalBinds' naming an argument's variable over nothing (M27)"),
     ("dict tuple", "a use or a construct has one dictionary for each predicate it needs (Faxen 2002, fig. 28, dict tuple)"),
     ("dict var", "a dictionary parameter is one of an enclosing abstraction, of the predicate wanted (fig. 28, dict var)"),
     ("dict inst", "an instance's dictionary is the wanted class's at the wanted type, of its context's (fig. 28, dict inst)"),
     ("dict super", "a superclass's dictionary is taken from a subclass's, one step (fig. 28, dict super)"),
     ("super", "an instance's superclass dictionaries are one for each direct superclass, in the class's order"),
     ("method", "an instance's method is bound at its class's type for it at the instance"),
     ("slot", "a class's dictionary holds its methods in its declaration's order, a slot each (D31's layout)"),
     ("scc", "a group across a cycle's modules has one context, and is defaulted where its predicates arose (D30)")]

  (* `replay {modules, records, env, derived, fault}` holds
     the records to the rules, the derived instances' methods' (`derived`,
     as HsDerive made them) as a user's; the classes and instances are
     HsLintClasses' as the second inference left them. *)
  fun replay {modules : E.module list, groups : E.module list list, records : V.table, env : HsInfer.env,
              derived : (string * string * A.decl list) list, fault = f} =
    let
      val () = fault := f
      val src : source = {names = ref M.empty, lits = ref M.empty, binders = ref M.empty, args = ref M.empty, decls = ref [],
                          instances = ref []}
      val () = List.app (fn {id, ast, ...} => walk (id, ast, src)) modules
      (* the records of the modules given, and of their derived instances'
         methods: a saved world's records hold the whole library's, of
         modules the program does not reach (RhcWorld) *)
      val files =
        List.foldl (fn (f, m) => M.insert (m, f, ()))
          M.empty
          (List.map (fn {ast = A.Module ({span, ...}, _), ...} : E.module => #file span) modules
           @ List.concat (List.map (fn (mid, _, decls) =>
                                      if List.exists (fn {id, ...} : E.module => id = mid) modules
                                      then List.map (fn A.D ({span, ...}, _) => #file span) decls
                                      else [])
                            derived))
      (* whether a node's key, `KIND@FILE:START-STOP`, is of one of those
         files: read in place, since a world's table holds some 16,000
         nodes of which a program's are a few *)
      val fileList = M.foldli (fn (f, (), acc) => f :: acc) [] files
      fun given key =
        case CharVector.findi (fn (_, c) => c = #"@") key of
          SOME (i, _) =>
            let
              val n = size key
              fun digits j = j >= n orelse ((Char.isDigit (String.sub (key, j)) orelse String.sub (key, j) = #"-")
                                            andalso digits (j + 1))
              fun at f =
                let
                  val m = size f
                  fun same j = j >= m orelse (String.sub (key, i + 1 + j) = String.sub (f, j) andalso same (j + 1))
                in
                  i + 1 + m < n andalso String.sub (key, i + 1 + m) = #":" andalso same 0 andalso digits (i + 2 + m)
                end
            in
              List.exists at fileList
            end
        | NONE => false
      val all = List.filter (fn (key, _) => given key) (V.all records)
      (* a derived instance's methods, made as a user's would be (D54): its
         record is at its class's name in the deriving clause *)
      val instanceAt =
        List.foldl (fn ((key, recs), m) =>
                      List.foldl (fn (V.Instance {inst, ...}, m) =>
                                       if String.isPrefix "instance@" key then M.insert (m, inst, key) else m
                                   | (_, m) => m)
                        m recs)
          M.empty all
      val () =
        List.app (fn (mid, inst, decls) =>
                    (walkDecls (mid, decls, src);
                     case M.find (instanceAt, inst) of
                       SOME key => #instances src := (spanOfKey (String.extract (key, size "instance@", NONE)),
                                                      #name (#1 (E.ofInstanceId inst)), decls)
                                                     :: !(#instances src)
                     | NONE => ()))
          derived
      fun parse key =
        case CharVector.findi (fn (_, c) => c = #"@") key of
          SOME (i, _) => (String.substring (key, 0, i), String.extract (key, i + 1, NONE))
        | NONE => (key, "")
      fun recordsAt (kind, span) = V.find (records, V.node (kind, span))
      (* an instance's context, over its generic variables, in the order
         of the checker's dictionaries: the checker's own context
         (HsClasses.findInstance), held to HsLint's, written or least, as
         the same predicates, since their order is the checker's to choose
         (a derived instance's is its fixpoint's); NONE where HsLint has no
         such instance *)
      fun instanceContext (span, inst : string) : (C.inst * T.pred list) option =
        let
          val (cls, tc) = E.ofInstanceId inst
          val keys = case CharVector.findi (fn (_, ch) => ch = #"@") inst of
                       SOME (i, _) => SOME (String.substring (inst, 0, i), String.extract (inst, i + 1, NONE))
                     | NONE => NONE
          (* M22: an instance found by matching, `CLS@{HEAD}`, by its head *)
          val flex = isFlex inst
        in
          case (if flex then List.find (fn i => not (C.simpleInst i) andalso SOME (E.flexKey (#head i)) = Option.map #2 keys)
                               (C.instsOf cls)
                else M.find (!C.heads, C.headKey (cls, tc))) of
            SOME (i as {context = mine, ...}) =>
              let
                val theirs =
                  case keys of
                    SOME (c, t) =>
                      if flex then
                        (case HsClasses.instanceById (HsInfer.classes env, inst) of
                           SOME {ctx, ...} => List.map convPred ctx
                         | NONE => mine)
                      else
                      (case HsClasses.findInstance (HsInfer.classes env, c, t) of
                         SOME {ctx, ...} => List.map convPred ctx
                       | NONE => mine)
                  | NONE => mine
                fun within (a, b) = List.all (fn p => List.exists (fn q => T.predEq (p, q)) b) a
              in
                if length mine = length theirs andalso within (mine, theirs) andalso within (theirs, mine) then
                  SOME (i, theirs)
                else
                  breach (span, "dict inst", "the instance " ^ #name cls ^ " " ^ #name tc ^ " has the context " ^
                                             String.concatWith ", " (List.map T.showPred theirs) ^ ", and its " ^
                                             (if #derived i then "least " else "") ^ "context is " ^
                                             String.concatWith ", " (List.map T.showPred mine))
              end
          | NONE => NONE
        end
      (* the parameters of every abstraction: a binder's, a signature's, an
         instance's context's, a class's (by its class alone) *)
      val params : (string * T.pred option) list ref = ref []
      fun addParam (p, q) = params := (p, q) :: !params
      val () =
        List.app
          (fn (key, recs) =>
             List.app
               (fn V.Binding {scheme = {ctx, ...}, params = ps} =>
                     (* a class's default method takes the class's
                        parameter first, then one for each predicate of its
                        own context: the predicates are the last ones *)
                     let val extra = length ps - length ctx
                     in
                       if extra < 0 then ()
                       else ListPair.app (fn (p, q) => addParam (p, SOME (convPred q))) (List.drop (ps, extra), ctx)
                     end
                 | V.Instance {inst, vars, params = ps, ...} =>
                     let
                       val span = spanOfKey (#2 (parse key))
                       val ctx =
                         case instanceContext (span, inst) of
                           SOME (_, context) =>
                             let val ts = Vector.fromList (List.map rigid vars)
                             in List.map (fn p => SOME (T.instPred ts p)) context handle Subscript => [] end
                         | NONE => []
                     in
                       ListPair.app addParam (ps, ctx)
                     end
                 | V.Class {param} => addParam (param, NONE)
                 (* a default taken by an instance: the method's own
                    context's parameters (DefaultSignatures) *)
                 | V.DefaultMethod {params = ps, ...} => List.app (fn p => addParam (p, NONE)) ps
                 | _ => ())
               recs)
          all
      val paramOf = fn p => List.find (fn (q, _) => q = p) (!params)

      (* M22: a superclass's name in a dictionary, `KEY/i`, as HsLint's
          classes have it, `QUAL NAME/i`; Haskell 98's, its class's key *)
      fun tagOf super =
        case splitTag super of
          SOME (k, i) => T.idKey (idOfKey k) ^ "/" ^ Int.toString i
        | NONE => T.idKey (idOfKey super)
      (* the predicate a dictionary proves, where it can be read off *)
      fun provedBy d =
        case d of
          V.DParam n => (case paramOf n of SOME (_, SOME q) => SOME q | _ => NONE)
        | V.DInst {inst, tys, ...} =>
            (case instanceContext (HsSource.noSpan, inst) of
               SOME ({head, ...}, _) => SOME (T.instPred (Vector.fromList (List.map conv tys)) head)
             | NONE => NONE)
        | V.DSuper {dict, super, ...} =>
            (case provedBy dict of
               SOME q => Option.map #1 (List.find (fn (_, tag) => tag = tagOf super) (C.superPreds q))
             | NONE => NONE)

      (* `proves (span, d, p)`: the dictionary `d` proves the predicate `p` *)
      fun proves (span, d, p as T.IsIn (c, ts)) =
        case d of
          V.DParam n =>
            let val n = if faulty "dict var" then "dFault" else n
            in
              case paramOf n of
                SOME (_, SOME q) =>
                  if T.predEq (p, q) then ()
                  else breach (span, "dict var", "the parameter " ^ n ^ " is a dictionary of " ^ T.showPred q ^
                                                 ", and " ^ T.showPred p ^ " is wanted")
              | SOME (_, NONE) => ()
              | NONE => breach (span, "dict var", "the dictionary parameter " ^ n ^ " is no parameter of an enclosing " ^
                                                  "abstraction (" ^ T.showPred p ^ " is wanted)")
            end
        | V.DInst {inst, tys, args} =>
            if isFlex inst then
              (* M22: an instance found by matching: its head at its types is
                 the predicate *)
              let
                val inst = if faulty "dict inst" then inst ^ "Fault" else inst
                val cls = #1 (E.ofInstanceId inst)
              in
                case instanceContext (span, inst) of
                  SOME ({head = T.IsIn (_, hs), arity, ...}, context) =>
                    let
                      val g = Vector.fromList (List.map conv tys)
                    in
                      if arity <> Vector.length g then breach (span, "dict inst", "the instance " ^ inst ^ " has another arity")
                      else if not (T.idEq (cls, c) andalso ListPair.allEq T.same (List.map (T.inst g) hs, ts)) then
                        breach (span, "dict inst", "the instance " ^ inst ^ " is given where " ^ T.showPred p ^ " is wanted")
                      else if length args <> length context then
                        breach (span, "dict tuple", "the instance " ^ inst ^ " is given " ^ Int.toString (length args) ^
                                                    " dictionaries for a context of " ^ Int.toString (length context))
                      else ListPair.app (fn (a, q) => proves (span, a, T.instPred g q)) (args, context)
                    end
                | NONE => breach (span, "dict inst", "no instance " ^ inst ^ " is declared")
              end
            else
            let
              val inst = if faulty "dict inst" then inst ^ "Fault" else inst
              val (cls, tc) = case CharVector.findi (fn (_, ch) => ch = #"@") inst of
                                SOME (i, _) => (idOfKey (String.substring (inst, 0, i)), idOfKey (String.extract (inst, i + 1, NONE)))
                              | NONE => (idOfKey inst, idOfKey "")
              val (h, targs) = case ts of [t] => T.spine t | _ => (T.TGen ~1, [])
              val wanted = case h of T.TCon {id, ...} => SOME id | _ => NONE
              val () =
                if T.idEq (cls, c) andalso (case wanted of SOME w => T.idEq (w, tc) | NONE => false) then ()
                else breach (span, "dict inst", "the instance " ^ #name cls ^ " " ^ #name tc ^ " is given where " ^
                                                T.showPred p ^ " is wanted")
              val tys' = List.map conv tys
              val () =
                if length tys' = length targs andalso ListPair.all T.same (tys', targs) then ()
                else breach (span, "dict inst", "the instance " ^ #name cls ^ " " ^ #name tc ^ " is taken at " ^
                                                String.concatWith " " (List.map (fn t => T.showTyAt (2, t)) tys') ^
                                                ", other than " ^ T.showPred p ^ "'s types")
              val ctx =
                case instanceContext (span, inst) of
                  SOME ({arity, ...}, context) =>
                    if arity = length targs then List.map (T.instPred (Vector.fromList targs)) context
                    else breach (span, "dict inst", "the instance " ^ #name cls ^ " " ^ #name tc ^ " has another arity")
                | NONE => breach (span, "dict inst", "no instance " ^ #name cls ^ " " ^ #name tc ^ " is declared or derived")
            in
              if length args = length ctx then ListPair.app (fn (a, q) => proves (span, a, q)) (args, ctx)
              else breach (span, "dict tuple", "the instance " ^ #name cls ^ " " ^ #name tc ^ " is given " ^
                                               Int.toString (length args) ^ " dictionaries for a context of " ^
                                               Int.toString (length ctx))
            end
        | V.DSuper {dict, cls, super} =>
            if isSome (splitTag super) then
              (* M22: the `i`th superclass of a class of several parameters,
                 or of one on a type of its parameter: what the subclass's
                 dictionary proves, then its superclass *)
              (case provedBy dict of
                 SOME q =>
                   (case List.find (fn (_, tag) => tag = tagOf super) (C.superPreds q) of
                      SOME (sp, _) =>
                        if T.predEq (sp, p) andalso not (faulty "dict super") then proves (span, dict, q)
                        else breach (span, "dict super", "the superclass " ^ T.showPred sp ^ " is given where " ^
                                                         T.showPred p ^ " is wanted")
                    | NONE => breach (span, "dict super", super ^ " is no superclass of " ^ T.showPred q))
               | NONE =>
                   (* the class's own dictionary, in a default method: by its
                      class alone *)
                   (case (dict, C.moreOf (idOfKey cls)) of
                      (V.DParam n, SOME {supers, ...}) =>
                        (case (paramOf n, List.find (fn (_, tag) => tag = tagOf super) supers) of
                           (SOME (_, NONE), SOME (T.IsIn (s, _), _)) =>
                             if T.idEq (s, c) andalso not (faulty "dict super") then ()
                             else breach (span, "dict super", super ^ " is given where " ^ T.showPred p ^ " is wanted")
                         | _ => breach (span, "dict super", "a superclass of a dictionary whose predicate is not known"))
                    | _ => breach (span, "dict super", "a superclass of a dictionary whose predicate is not known")))
            else
            let
              val super = if faulty "dict super" then cls else super
              val sub = idOfKey cls
              val sup = idOfKey super
            in
              if not (T.idEq (sup, c)) then
                breach (span, "dict super", "a dictionary of " ^ #name sup ^ " is given where " ^ T.showPred p ^ " is wanted")
              else if not (List.exists (fn s => T.idEq (s, sup)) (C.supers sub)) then
                breach (span, "dict super", #name sup ^ " is no direct superclass of " ^ #name sub ^ " (a superclass path)")
              else proves (span, dict, T.IsIn (sub, ts))
            end

      (* the context a use instantiates *)
      fun wanted (span, q : A.qname, tys : H.ty list) : T.pred list option =
        if #qual q = "" andalso CharVector.exists (fn c => c = #"#") (#name q) then
          case M.find (!(#binders src), #file span ^ " " ^ T.idKey q) of
            SOME b =>
              (case recordsAt ("bind", b) of
                 V.Binding {scheme = {vars, ctx, ...}, ...} :: _ =>
                   SOME (List.map (convPred o H.mapPred (substNamed (vars, tys))) ctx)
               (* M26: a variable a polytype was given for, used at its
                  types: the polytype's context at them *)
               | V.Mono (H.TForall (vs, ps, _)) :: _ =>
                   if length vs <> length tys then NONE
                   else SOME (List.map (convPred o H.mapPred (fn t => H.substRigid (ListPair.map (fn (({id, ...}, _), u) => (id, u))
                                                                                                    (vs, tys), t))) ps)
               | V.Mono _ :: _ => SOME []
               | _ => NONE)
          | NONE => NONE
        else if #qual q = "" then SOME []
        else
          case HsInfer.valueScheme (env, HsModules.key {space = HsModules.Value, home = #qual q, name = #name q}) of
            SOME {ctx, ...} => SOME (List.map (convPred o H.mapPred (fn t => H.substGen (tys, t))) ctx)
          | NONE => NONE


      (* the dictionaries of each record *)
      fun check (key, recs) =
        let
          val (kind, rest) = parse key
          val span = spanOfKey rest
        in
          if #file span = "" then ()
          else if kind = "inst" orelse kind = "patinst" then
            (* M26: a polytype instantiated where an expression has it, a
               `forall` at a time: the dictionaries of each one's context
               at its instance's types *)
            let
              val uses = List.mapPartial (fn V.Use u => SOME u | _ => NONE) recs
              val polys = List.mapPartial (fn V.Mono t => SOME t | _ => NONE) recs
            in
              if length uses <> length polys then
                breach (span, "dict tuple", "an instance of a polytype with no polytype recorded")
              else
                ListPair.app
                  (fn ({tys, dicts}, H.TForall (vs, ps, _)) =>
                        let
                          val s = ListPair.map (fn (({id, ...}, _), u) => (id, u)) (vs, tys)
                          val wanted = List.map (convPred o H.mapPred (fn t => H.substRigid (s, t))) ps
                        in
                          if length dicts = length wanted andalso length vs = length tys then
                            ListPair.app (fn (d, p) => proves (span, d, p)) (dicts, wanted)
                          else breach (span, "dict tuple", "a polytype is instantiated at " ^ Int.toString (length tys) ^
                                                           " types with " ^ Int.toString (length dicts) ^
                                                           " dictionaries, and its context has " ^
                                                           Int.toString (length wanted) ^ " predicates")
                        end
                    | _ => breach (span, "dict tuple", "an instance of a type that is not a polytype"))
                  (uses, polys)
            end
          else
            List.app
              (fn r =>
                 case (kind, r) of
                   ("use", V.Use {tys, dicts}) =>
                     (case M.find (!(#names src), rest) of
                        SOME q =>
                          (case wanted (span, q, tys) of
                             SOME ps =>
                               let val dicts = if not (null dicts) andalso faulty "dict tuple" then List.take (dicts, length dicts - 1)
                                               else dicts
                               in
                                 if length dicts = length ps then ListPair.app (fn (d, p) => proves (span, d, p)) (dicts, ps)
                                 else breach (span, "dict tuple", "`" ^ #name q ^ "` is used with " ^ Int.toString (length dicts) ^
                                                                  " dictionaries, and its context at its types has " ^
                                                                  Int.toString (length ps) ^ " predicates")
                               end
                           | NONE => ())
                      | NONE => ())
                 | (k, V.Overloaded {ty, dicts}) =>
                     let
                       val lit = getOpt (M.find (!(#lits src), rest), "Num")
                       val classes =
                         case k of
                           "lit" => [lit]
                         | "neg" => ["Num"]
                         | "enum" => ["Enum"]
                         | "do" => ["Monad"]
                         | "patlit" => ["Eq", lit]
                         | "npk" => ["Integral"]
                         | _ => []
                       val got = List.map (fn (c, _) => #name (idOfKey c)) dicts
                       fun member (x, xs) = List.exists (fn y => y = x) xs
                     in
                       if null classes orelse (List.all (fn c => member (c, classes)) got
                                               andalso List.all (fn c => member (c, got)) classes)
                       then List.app (fn (c, d) => proves (span, d, T.IsIn (idOfKey c, [conv ty]))) dicts
                       else breach (span, "dict tuple", "the " ^ k ^ " is given dictionaries of " ^
                                                        String.concatWith ", " got ^ ", and its translation names " ^
                                                        String.concatWith ", " classes)
                     end
                 | ("instance", V.Instance {inst, vars, supers, ...}) =>
                     if isFlex inst orelse isSome (C.moreOf (#1 (E.ofInstanceId inst))) then
                       (* M22: an instance found by matching, or of a class of
                          several parameters: its superclasses' predicates at
                          its head *)
                       (case instanceContext (span, inst) of
                          SOME ({head, ...}, _) =>
                            let
                              val wanted = C.superPreds (T.instPred (Vector.fromList (List.map rigid vars)) head)
                              val supers = if length supers >= 2 andalso faulty "super" then List.rev supers else supers
                              (* the class a dictionary is of, where it can be read off *)
                              fun classOf d =
                                case d of
                                  V.DInst {inst, ...} => SOME (#1 (E.ofInstanceId inst))
                                | V.DSuper {super, ...} => SOME (idOfKey (case splitTag super of SOME (k, _) => k | NONE => super))
                                | V.DParam n => (case paramOf n of SOME (_, SOME (T.IsIn (c, _))) => SOME c | _ => NONE)
                            in
                              if length supers <> length wanted then
                                breach (span, "super", "the instance " ^ inst ^ " has " ^ Int.toString (length supers) ^
                                                       " superclass dictionaries, and its class " ^ Int.toString (length wanted))
                              else
                                ListPair.app (fn (d, (sp as T.IsIn (s, _), _)) =>
                                                case classOf d of
                                                  SOME c => if T.idEq (c, s) then proves (span, d, sp)
                                                            else breach (span, "super", "the instance " ^ inst ^ " has a dictionary of " ^
                                                                                        #name c ^ " in the place of " ^ #name s ^
                                                                                        "'s (a superclass path wrong)")
                                                | NONE => proves (span, d, sp))
                                  (supers, wanted)
                            end
                        | NONE => breach (span, "super", "no instance " ^ inst ^ " is declared"))
                     else
                     let
                       val (cls, tc) = E.ofInstanceId inst
                       val kind = getOpt (E.tyconKind tc, T.Star)
                       val head = List.foldl (fn (v, f) => T.TAp (f, rigid v)) (T.TCon {id = tc, kind = kind}) vars
                       val supers = if length supers >= 2 andalso faulty "super" then List.rev supers else supers
                       val wantedSupers = C.supers cls
                       fun classOf d =
                         case d of
                           V.DInst {inst, ...} =>
                             (case CharVector.findi (fn (_, c) => c = #"@") inst of
                                SOME (i, _) => SOME (idOfKey (String.substring (inst, 0, i)))
                              | NONE => NONE)
                         | V.DSuper {super, ...} => SOME (idOfKey super)
                         | V.DParam n => (case paramOf n of SOME (_, SOME (T.IsIn (c, _))) => SOME c | _ => NONE)
                     in
                       if length supers <> length wantedSupers then
                         breach (span, "super", "the instance " ^ #name cls ^ " " ^ #name tc ^ " has " ^
                                                Int.toString (length supers) ^ " superclass dictionaries, and " ^ #name cls ^
                                                " has " ^ Int.toString (length wantedSupers) ^ " direct superclasses")
                       else
                         ListPair.app
                           (fn (d, s) =>
                              case classOf d of
                                SOME c => if T.idEq (c, s) then proves (span, d, T.IsIn (s, [head]))
                                          else breach (span, "super", "the instance " ^ #name cls ^ " " ^ #name tc ^
                                                                      " has a dictionary of " ^ #name c ^ " in the place of " ^
                                                                      #name s ^ "'s (a superclass path wrong)")
                              | NONE => proves (span, d, T.IsIn (s, [head])))
                           (supers, wantedSupers)
                     end
                 | ("instance", V.DefaultMethod {method, vars = mvs, dicts, ...}) =>
                     (* DefaultSignatures: the default's own context at the
                        instance's types, each predicate's dictionary *)
                     (case List.find (fn V.Instance _ => true | _ => false) recs of
                        SOME (V.Instance {inst, vars, ...}) =>
                          if isFlex inst then ()
                          else
                            let
                              val (_, tc) = E.ofInstanceId inst
                              val head = List.foldl (fn (v, f) => T.TAp (f, rigid v))
                                                    (T.TCon {id = tc, kind = getOpt (E.tyconKind tc, T.Star)}) vars
                            in
                              case M.find (!E.methods, T.idKey (E.idOfKey method) ^ " default") of
                                SOME {scheme = T.Forall (_, (_ :: preds, _)), ...} =>
                                  let
                                    val ts = Vector.fromList (head :: List.map rigid mvs)
                                    val dicts = if not (null dicts) andalso faulty "dict tuple" then List.take (dicts, length dicts - 1)
                                                else dicts
                                  in
                                    if length preds <> length dicts then
                                      breach (span, "dict tuple", "the default of " ^ #name (E.idOfKey method) ^ " is given " ^
                                                                  Int.toString (length dicts) ^ " dictionaries, and its " ^
                                                                  "context has " ^ Int.toString (length preds) ^ " predicates")
                                    else ListPair.app (fn (d, p) => proves (span, d, T.instPred ts p)) (dicts, preds)
                                  end
                              | _ => breach (span, "dict tuple", "the default of " ^ #name (E.idOfKey method) ^ " has no " ^
                                                                 "default signature")
                            end
                      | _ => breach (span, "dict tuple", "a default's dictionaries with no instance"))
                 | ("instance", V.Via {ty, dict}) =>
                     (* GND's and DerivingVia's: the representation's
                        dictionary, which the instance's is, cast whole: the
                        representation HsLint's own (D37), the dictionary of
                        the class at it *)
                     (case List.find (fn V.Instance _ => true | _ => false) recs of
                        SOME (V.Instance {inst, vars, ...}) =>
                          let
                            val (cls, tc) = E.ofInstanceId inst
                            (* of a class of several parameters, by its head
                               (MultiParamTypeClasses) *)
                            val key = case (isFlex inst, CharVector.findi (fn (_, ch) => ch = #"@") inst) of
                                        (true, SOME (i, _)) => T.idKey cls ^ "\t" ^ String.extract (inst, i + 1, NONE)
                                      | _ => T.idKey cls ^ "\t" ^ T.idKey tc
                            val named = if isFlex inst then inst else #name cls ^ " " ^ #name tc
                          in
                            case M.find (!HsLintEnv.reps, key) of
                              SOME (tys as _ :: _) =>
                                let
                                  val all = List.map (T.inst (Vector.fromList (List.map rigid vars))) tys
                                  val mine = List.last all
                                  val reused = if faulty "dict inst" then T.TCon {id = {qual = "", name = "Fault"}, kind = T.Star}
                                               else conv ty
                                in
                                  if T.same (mine, reused) then proves (span, dict, T.IsIn (cls, all))
                                  else breach (span, "dict inst", "the instance " ^ named ^ " reuses the " ^
                                                                  "dictionary at " ^ T.showTy reused ^ ", and its " ^
                                                                  "representation is " ^ T.showTy mine)
                                end
                            | _ => breach (span, "dict inst", "the instance " ^ named ^ " reuses a " ^
                                                             "dictionary, and it is derived by no representation")
                          end
                      | _ => breach (span, "dict inst", "a reused dictionary with no instance"))
                 | ("default", V.Defaulted {module_, ...}) =>
                       let
                         val home = List.find (fn {ast = A.Module ({span = s, ...}, _), ...} : E.module => #file s = #file span)
                                      modules
                       in
                         case home of
                           (* a module with CycleDefaultScc takes its cycle's
                              default (D30's --cycle-default=scc) *)
                           SOME {id, library = false, language, ...} =>
                             if HsLanguage.has (language, HsLanguage.CycleDefaultScc) then () else
                             let val module_ = if faulty "scc" then module_ ^ "Fault" else module_
                             in
                             if id = module_ orelse HsModules.moduleName id = module_ then ()
                             else breach (span, "scc", "a variable whose predicates arose in " ^ HsModules.moduleName id ^
                                                       " is defaulted by the default of " ^ module_ ^
                                                       ", and each module's default holds (D30)")
                             end
                         | _ => ()
                       end
                 | _ => ())
              recs
        end
      (* a binder's record: its type and its dictionary parameters *)
      fun bindRecord (decls, id) =
        case firstBinder (decls, id) of
          SOME s => (s, recordsAt ("bind", s))
        | NONE => (HsSource.noSpan, [])
      (* [bindg]: each group of each list of declarations, Rule 1 where
         the module has the restriction (M27) *)
      fun group (mid, decls) =
        let
          val signed = List.concat (List.map (fn A.D (_, A.DSig (vs, _, _)) => List.map nameOf vs | _ => []) decls)
          fun isSigned id = List.exists (fn s => T.idEq (s, id)) signed
          val restriction = HsLanguage.has (E.languageOf mid, HsLanguage.MonomorphismRestriction)
          val monoLocal = HsLanguage.has (E.languageOf mid, HsLanguage.MonoLocalBinds)
        in
          List.app
            (fn g =>
               let
                 val restricted =
                   restriction andalso
                   List.exists (fn HsLintInfer.Pat {simple = false, ...} => true
                                 | HsLintInfer.Pat {simple = true, vars, ...} => List.exists (not o isSigned) vars
                                 | HsLintInfer.Fun _ => false)
                     g
                 (* M27: under MonoLocalBinds, a group naming a variable an
                    argument's pattern binds generalises nothing *)
                 val () =
                   if not monoLocal then ()
                   else
                     let
                       val ownIds = List.concat (List.map HsLintInfer.bound g)
                       fun ours i = List.exists (fn i' => T.idEq (i, i')) ownIds
                       val own = List.map T.idKey ownIds
                       val file = #file (HsLintInfer.bindSpan (hd g))
                       (* the group's own clauses, whose variables are bound
                          inside it, not free in it *)
                       val clauses =
                         List.mapPartial (fn A.D ({span, ...}, A.DFun (f, _)) =>
                                               if ours (nameOf (HsLintInfer.funName f)) then SOME span else NONE
                                           | A.D ({span, ...}, A.DPat (p, _)) =>
                                               if List.exists ours (HsLintInfer.binders p) then SOME span else NONE
                                           | _ => NONE)
                           decls
                       fun inside (sp : HsSource.span) =
                         List.exists (fn (c : HsSource.span) => #file c = #file sp andalso #start c <= #start sp andalso
                                                                #stop sp <= #stop c)
                           clauses
                       fun argOutside k =
                         not (List.exists (fn k' => k' = k) own) andalso M.member (!(#args src), file ^ " " ^ k) andalso
                         (case M.find (!(#binders src), file ^ " " ^ k) of SOME sp => not (inside sp) | NONE => false)
                       val arg = List.find argOutside (List.concat (List.map HsLintInfer.fvBind g))
                     in
                       case arg of
                         NONE => ()
                       | SOME k =>
                           List.app
                             (fn id =>
                                let val (s, recs) = bindRecord (decls, id)
                                in
                                  List.app
                                    (fn V.Binding {params, scheme = {vars, ctx, ...}} =>
                                          if null params andalso null ctx andalso null vars then ()
                                          else breach (s, "bindg", "`" ^ HsLintInfer.plain id ^ "` is bound by a group of a " ^
                                                                   "module under MonoLocalBinds that names `" ^
                                                                   HsLintInfer.plain {qual = "", name = String.extract (k, 1, NONE)} ^
                                                                   "`, an argument's " ^
                                                                   "variable, and is generalised over " ^
                                                                   String.concatWith ", " (vars @ params) ^
                                                                   ": the group is not closed (GHC's NoGen)")
                                      | _ => ())
                                    recs
                                end)
                             (List.concat (List.map HsLintInfer.bound g))
                     end
               in
                 if not restricted then ()
                 else
                   List.app
                     (fn id =>
                        let val (s, recs) = bindRecord (decls, id)
                        in
                          List.app
                            (fn V.Binding {params, scheme = {ctx, ...}} =>
                                  let val params = if faulty "bindg" then "dFault" :: params else params
                                  in
                                    if null params andalso null ctx then ()
                                    else breach (s, "bindg", "`" ^ HsLintInfer.plain id ^ "` is bound by a restricted group " ^
                                                             "and abstracted over dictionaries, " ^
                                                             String.concatWith ", " params ^
                                                             ": MonoRes (Faxen 2002, Definition 2, p 338, with 4.5.5's " ^
                                                             "simple pattern binding, R18) does not hold")
                                  end
                              | _ => ())
                            recs
                        end)
                     (List.concat (List.map HsLintInfer.bound g))
               end)
            (HsLintInfer.groupsOf (HsLintInfer.bindsOf decls,
                                   fn _ => HsLanguage.has (E.languageOf mid, HsLanguage.RelaxedPolyRec),
                                   fn k => List.exists (fn s => T.idKey s = k) signed))
        end
      (* [scc]: a group across the modules of a cycle shares one context *)
      fun sccGroups (g : E.module list) =
        if length g < 2 then ()
        else
          let
            val tops = List.concat (List.map (fn {ast = A.Module (_, {decls, ...}), ...} => decls) g)
          in
            List.app
              (fn grp =>
                 let
                   val ids = List.concat (List.map HsLintInfer.bound grp)
                   val homes = List.foldl (fn (id, acc) => if List.exists (fn h => h = #qual id) acc then acc else #qual id :: acc)
                                 [] ids
                 in
                   if length homes < 2 then ()
                   else
                     let
                       val ctxs = List.mapPartial (fn id => case #2 (bindRecord (tops, id)) of
                                                              V.Binding {scheme = {ctx, ...}, ...} :: _ =>
                                                                SOME (id, List.map (fn {cls, ...} => cls) ctx)
                                                            | _ => NONE)
                                    ids
                       fun sorted xs = T.sortStrings xs
                     in
                       case ctxs of
                         (_, first) :: rest =>
                           List.app (fn (id, c) => if sorted c = sorted first then ()
                                                   else breach (HsSource.noSpan, "scc",
                                                                "`" ^ HsLintInfer.plain id ^ "` of a group across the " ^
                                                                "modules of a cycle has a context of its own: the group " ^
                                                                "is one bindG, of one context"))
                             rest
                       | [] => ()
                     end
                 end)
              (let
                 val signed = List.concat (List.map (fn A.D (_, A.DSig (vs, _, _)) => List.map nameOf vs | _ => []) tops)
                 fun relaxed b =
                   case HsLintInfer.bound b of
                     id :: _ => HsLanguage.has (E.languageOf (#qual id), HsLanguage.RelaxedPolyRec)
                   | [] => false
               in
                 HsLintInfer.groupsOf (HsLintInfer.bindsOf tops, relaxed, fn k => List.exists (fn s => T.idKey s = k) signed)
               end)
          end
      (* [method]: an instance's methods at their types there *)
      fun methods (span, cls : string, body) =
        let
          val recs = recordsAt ("instance", span)
        in
          case recs of
            V.Instance {inst, vars, ...} :: _ =>
              let
                val tc = #2 (E.ofInstanceId inst)
                val kind = getOpt (E.tyconKind tc, T.Star)
                val head = List.foldl (fn (v, f) => T.TAp (f, rigid v)) (T.TCon {id = tc, kind = kind}) vars
                (* M22: the types of an instance found by matching *)
                val heads =
                  if isFlex inst then
                    case instanceContext (span, inst) of
                      SOME ({head = T.IsIn (_, hs), ...}, _) => List.map (T.inst (Vector.fromList (List.map rigid vars))) hs
                    | NONE => [head]
                  else [head]
                val binds = HsLintInfer.bindsOf body
                val found =
                  List.mapPartial
                    (fn b =>
                       case HsLintInfer.bound b of
                         id :: _ =>
                           (case (M.find (!E.methods, T.idKey id), #2 (bindRecord (body, id))) of
                              (SOME m, r :: _) => SOME (id, m, r, #1 (bindRecord (body, id)))
                            | _ => NONE)
                       | [] => NONE)
                    binds
                val types = List.map (fn (_, _, r, _) => r) found
                fun text r = case r of
                               V.Binding {scheme = {ty, ...}, ...} => T.showTy (conv ty)
                             | V.Mono ty => T.showTy (conv ty)
                             | _ => ""
                (* the fault swaps two methods' records of different types *)
                val types = case types of
                              a :: b :: more => if text a <> text b andalso faulty "method" then b :: a :: more else types
                            | _ => types
              in
                ListPair.app
                  (fn ((id, {scheme = T.Forall (ks, (ps, t)), ...} : E.method, _, s), r) =>
                     let
                       val n = length heads
                       val gens = Vector.fromList (heads @ List.tabulate (length ks - n, fn i => T.TGen (i + n)))
                       val mine = T.inst gens t
                       val theirs = case r of
                                      V.Binding {scheme = {ty, ...}, ...} => SOME (conv ty)
                                    | V.Mono ty => SOME (conv ty)
                                    | _ => NONE
                     in
                       case theirs of
                         SOME th =>
                           if HsLintClaims.canonical (T.showTy th) = HsLintClaims.canonical (T.showTy mine) then ()
                           else breach (s, "method", "the method `" ^ HsLintInfer.plain id ^ "` of the instance " ^
                                                     cls ^
                                                     " " ^ #name tc ^ " is bound at " ^ T.showTy th ^ ", and its type there is " ^
                                                     T.showTy mine ^ " (a method's slot)")
                       | NONE => ()
                     end)
                  (found, types)
              end
          | _ => ()
        end
      (* [slot]: a class's methods, in the checker's classes, are its
         declaration's in order, the slots of its dictionary (D31; M15
         builds the dictionary and its selectors by them) *)
      fun slots ({class, decls, ...} : E.classDecl) =
        let
          val sigs = List.mapPartial (fn A.D ({span, ...}, A.DSig (vs, _, _)) => SOME (span, List.map nameOf vs)
                                       | _ => NONE)
                       decls
          val declared = List.concat (List.map #2 sigs)
          val span = case sigs of (s, _) :: _ => s | [] => HsSource.noSpan
          val key = HsModules.key {space = HsModules.Type, home = #qual class, name = #name class}
          fun names ids = String.concatWith ", " (List.map (fn {name, ...} : T.id => name) ids)
        in
          case HsClasses.findClass (HsInfer.classes env, key) of
            SOME {methods = ms, ...} =>
              let
                val theirs = List.map idOfKey ms
                val theirs = case theirs of
                               a :: b :: more => if faulty "slot" then b :: a :: more else theirs
                             | _ => theirs
              in
                if length theirs = length declared andalso ListPair.all T.idEq (theirs, declared) then ()
                else breach (span, "slot", "the class " ^ #name class ^ "'s dictionary holds its methods as " ^
                                           names theirs ^ ", and its declaration has them as " ^ names declared)
              end
          | NONE => ()
        end
    in
      List.app check all;
      List.app group (List.rev (!(#decls src)));
      List.app sccGroups groups;
      List.app methods (List.rev (!(#instances src)));
      (* the classes of the modules replayed: a unit's before it were
         replayed with it *)
      List.app slots (List.filter (fn {module, ...} : E.classDecl => List.exists (fn {id, ...} : E.module => id = module) modules)
                        (!E.classDecls));
      fault := ""
    end

  (* `claimsOf {modules, records, derived}`: the records as claims of the
     program's modules (HsLintClaims): each binding's type at the top
     level, and each default, its derived instances' methods' too, its
     predicates' classes the least that imply the rest, at no place; no
     kind or derived instance, which the records do not hold *)
  fun claimsOf {modules : E.module list, records : V.table, derived : (string * string * A.decl list) list}
               : HsLintClaims.claims =
    let
      val program = List.filter (fn {library, ...} => not library) modules
      fun text {vars, ctx, ty} =
        (case ctx of
           [] => ""
         | [p] => T.showPred (convPred p) ^ " => "
         | ps => "(" ^ String.concatWith ", " (List.map (T.showPred o convPred) ps) ^ ") => ")
        ^ T.showTy (conv ty)
      val bindings =
        List.concat
          (List.map
             (fn {id = mid, ast = A.Module (_, {decls, ...}), ...} =>
                let
                  val signed = List.concat (List.map (fn A.D (_, A.DSig (vs, _, _)) => List.map nameOf vs | _ => []) decls)
                in
                  List.mapPartial
                    (fn id =>
                       case firstBinder (decls, id) of
                         SOME s =>
                           (case V.find (records, V.node ("bind", s)) of
                              V.Binding {scheme, ...} :: _ =>
                                SOME {module = #qual id, name = #name id, scheme = text scheme,
                                      signed = List.exists (fn x => T.idEq (x, id)) signed}
                            | V.Mono ty :: _ =>
                                SOME {module = #qual id, name = #name id, scheme = T.showTy (conv ty),
                                      signed = List.exists (fn x => T.idEq (x, id)) signed}
                            | _ => NONE)
                       | NONE => NONE)
                    (List.concat (List.map HsLintInfer.bound (HsLintInfer.bindsOf decls)))
                  (* a foreign import's variable, at its own type (8.4) *)
                  @ List.mapPartial
                      (fn A.D (_, A.DForeign {export = false, var, ...}) =>
                            let val id = nameOf var
                            in
                              case V.find (records, V.node ("bind", nameSpan var)) of
                                V.Binding {scheme, ...} :: _ => SOME {module = #qual id, name = #name id, scheme = text scheme, signed = true}
                              | _ => NONE
                            end
                        | _ => NONE)
                      decls
                end)
             program)
      (* the program's files, and those of its derived instances' methods *)
      val files =
        List.map (fn {ast = A.Module ({span, ...}, _), ...} : E.module => #file span) program
        @ List.concat (List.map (fn (mid, _, decls) =>
                                   if List.exists (fn {id, ...} : E.module => id = mid) program
                                   then List.map (fn A.D ({span, ...}, _) => #file span) decls
                                   else [])
                         derived)
      fun least classes =
        List.filter (fn c => not (List.exists (fn d => not (T.idEq (c, d))
                                                       andalso List.exists (fn e => T.idEq (e, c)) (C.closure d))
                                    classes))
          classes
      val defaults =
        List.concat
          (List.map
             (fn (key, recs) =>
                List.mapPartial
                  (fn V.Defaulted {preds, module_, choice, ...} =>
                        if String.isPrefix "default@" key
                           andalso List.exists (fn f => String.isPrefix ("default@" ^ f ^ ":") key) files then
                          let
                            val classes =
                              List.rev
                                (List.foldl (fn ({cls, ...} : H.pred, acc) =>
                                               let val c = idOfKey cls
                                               in if List.exists (fn d => T.idEq (c, d)) acc then acc else c :: acc end)
                                   [] preds)
                          in
                            SOME {module = module_, place = "",
                                  preds = String.concatWith ", " (T.sortStrings (List.map (fn c => #name c ^ " a") (least classes))),
                                  choice = T.showTy (conv choice)}
                          end
                        else NONE
                    | _ => NONE)
                  recs)
             (V.all records))
    in
      {kinds = [], derived = [], bindings = bindings, defaults = defaults, whole = false}
    end
end
