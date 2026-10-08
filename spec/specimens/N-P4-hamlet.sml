(* ===================================================================== *)
(* N-P4-hamlet.sml -- specimen N of The Definition of Standard ML        *)
(* (Revised, 1997) as a SHALLOW EMBEDDING in Standard ML, paradigm P4:   *)
(* the discipline of HaMLet (Rossberg 1999-2025).                        *)
(*                                                                       *)
(*   - One function clause per rule of the book, in the book's order,    *)
(*     each headed `(* [Rule n] *)`. Where several rules share one       *)
(*     conclusion phrase and differ only in a premise's outcome (97-103, *)
(*     104-106, 109-111, 112/113, 124/125, 133/134, 135-137, 144-148,    *)
(*     34/35) SML's first-match clauses cannot carry them as separate    *)
(*     clauses: they are one clause with one labelled branch per rule,   *)
(*     exactly as HaMLet writes them (ElabCore.sml:  [Rules 34 and 35];  *)
(*     EvalCore.sml: [Rules 97 to 103]).                                 *)
(*   - The semantic objects are SML datatypes (Sections 4.2, 6.3, 5.1,   *)
(*     7.2). Types carry unification variables as refs (HaMLet's         *)
(*     Undetermined / Determined); instantiation (rule 2) invents them,  *)
(*     Clos (rule 15) turns the unsolved ones into bound type variables. *)
(*   - The STATE CONVENTION of Section 6.7 is made explicit: every       *)
(*     dynamic function takes the state s as its first parameter and     *)
(*     returns (result, s'). HaMLet keeps s in a global ref instead       *)
(*     ("we only pass the state where necessary"); here the threading    *)
(*     is written out so that it can be counted.                         *)
(*   - The EXCEPTION CONVENTION is the SML exception `Pack of ExVal *    *)
(*     State`: a packet must carry the state it was raised in, because   *)
(*     the state is threaded functionally. Rule 104, the only rule exempt *)
(*     from the convention, is the one `handle` in the evaluator.        *)
(*   - FAIL is a datatype result (`orFAIL`), not an exception as in      *)
(*     HaMLet, so that rules 103/110/113/125/134/137/145/147 are visible *)
(*     branches.                                                         *)
(*   - Derived forms (Appendix A): expanded by functions on the bare     *)
(*     syntax (structure Derived), as HaMLet does at parse time           *)
(*     (DerivedFormsCore.sml); the rules never see `case`, `if`, `fun`,  *)
(*     tuples or infix.                                                  *)
(*   - A derivation trace: each clause logs `[rule n] conclusion` after  *)
(*     its premises, indented by depth, so the output reads as the       *)
(*     derivation tree (premises above, conclusion below).               *)
(*   - Overloading (Appendix E) and flexible records (4.11) are not       *)
(*     implemented: N's initial basis has + - * < on int only.           *)
(*   - Rules outside N's 88 that the program needs as scaffolding        *)
(*     (36/39/48 for tuple patterns and parenthesised types, 92/95/138/  *)
(*     142, the strdec/sigexp/spec rules 56-65/68-80, the dynamic 151/   *)
(*     152/156-162/166-167/174-177/182, the top-level 87/184) are       *)
(*     marked `outside N`.                                               *)
(*                                                                       *)
(* Build:  mlton -output tools/p4-run/n-p4 specimens/N-P4-hamlet.sml     *)
(*         sml specimens/N-P4-hamlet.sml < /dev/null                     *)
(* ===================================================================== *)

exception Error of string                 (* a static or runtime type error: the derivation does not exist *)
fun check (true, _)    = ()
  | check (false, msg) = raise Error msg

(* --------------------------------------------------------------------- *)
(* Finite maps and sets (the book's `A -fin-> B` and `set A`)             *)
(* --------------------------------------------------------------------- *)

structure Map =
struct
  type 'a map = (string * 'a) list          (* later bindings shadow earlier ones *)
  val empty : 'a map = []
  fun find (m : 'a map, k) =
      case List.find (fn (k', _) => k' = k) m of SOME (_, v) => SOME v | NONE => NONE
  fun inDomain (m, k) = Option.isSome (find (m, k))
  fun singleton (k, v) = [(k, v)]
  fun insert (m, k, v) = (k, v) :: m                       (* m + {k |-> v} *)
  fun plus (m1, m2) = m2 @ m1                              (* m1 + m2: m2 wins *)
  fun entries (m : 'a map) =                               (* the visible bindings, oldest first *)
      let fun go ([], _) = []
            | go ((k, v) :: r, seen) =
                if List.exists (fn k' => k' = k) seen then go (r, seen)
                else (k, v) :: go (r, k :: seen)
      in rev (go (m, [])) end
  fun dom m = List.map #1 (entries m)
  fun isEmpty m = null (entries m)
  fun map f m = List.map (fn (k, v) => (k, f v)) m
  fun mapi f m = List.map (fn (k, v) => (k, f (k, v))) m
  fun all p m = List.all p (entries m)
  fun app f m = List.app f (entries m)
  fun foldl f z m = List.foldl f z (entries m)
  fun disjointDom (m1, m2) = not (List.exists (fn k => inDomain (m2, k)) (dom m1))
end

structure Set =
struct
  fun mem eq (x, s) = List.exists (fn y => eq (x, y)) s
  fun add eq (s, x) = if mem eq (x, s) then s else x :: s
  fun union eq (s1, s2) = List.foldl (fn (x, s) => add eq (s, x)) s2 s1
  fun unions eq ss = List.foldl (fn (s, acc) => union eq (s, acc)) [] ss
  fun diff eq (s1, s2) = List.filter (fn x => not (mem eq (x, s2))) s1
  fun inter eq (s1, s2) = List.filter (fn x => mem eq (x, s2)) s1
  fun subset eq (s1, s2) = List.all (fn x => mem eq (x, s2)) s1
  fun disjoint eq (s1, s2) = null (inter eq (s1, s2))
end

(* --------------------------------------------------------------------- *)
(* The derivation trace                                                   *)
(* --------------------------------------------------------------------- *)

structure Trace =
struct
  val enabled = ref true
  val depth   = ref 0
  val owner   = ref ~1                 (* depth whose packet conclusion was already logged *)
  val showExn : (exn -> string) ref = ref (fn ex => "does not apply: " ^ General.exnName ex)
  val count   = ref 0                  (* rule instances in the derivation *)
  fun pad d = CharVector.tabulate (2 * d, fn _ => #" ")
  fun emit d s = if !enabled then print (pad d ^ s ^ "\n") else ()
  (* rule n show body: the premises run one level deeper; the conclusion is logged at this level *)
  fun rule (n : unit -> string) (show : 'a -> string) (body : unit -> 'a) : 'a =
      let val d = !depth
          val _ = depth := d + 1
          val r = body () handle ex =>
                    ( depth := d
                    ; if !owner = d then owner := ~1
                      else emit d ("[rule " ^ n () ^ "] " ^ !showExn ex)
                    ; raise ex )
      in depth := d; count := !count + 1; emit d ("[rule " ^ n () ^ "] " ^ show r); r end
  (* raiseAs n concl ex: rule n's own conclusion is the packet ex (rules 103, 106, 107, 125) *)
  fun raiseAs n concl ex =
      ( count := !count + 1
      ; emit (!depth - 1) ("[rule " ^ n ^ "] " ^ concl)
      ; owner := !depth - 1
      ; raise ex )
end

(* --------------------------------------------------------------------- *)
(* 2  The syntax of N (Figures 2-4, 6-8), as datatypes                      *)
(* --------------------------------------------------------------------- *)

structure IdStatus = struct datatype t = v | c | e
                            fun toString v = "v" | toString c = "c" | toString e = "e" end

structure Syntax =
struct
  type VId = string   type Lab = string   type TyCon = string   type TyVar = string
  type StrId = string type FunId = string type SigId = string
  type LongVId = StrId list * VId
  type LongTyCon = StrId list * TyCon
  type LongStrId = StrId list * StrId

  datatype SCon = INTscon of int | STRINGscon of string

  datatype AtExp  = SCONAtExp of SCon | IDAtExp of LongVId | RECORDAtExp of ExpRow option
                  | LETAtExp of Dec * Exp | PARAtExp of Exp
  and ExpRow      = ExpRow of Lab * Exp * ExpRow option
  and Exp         = ATExp of AtExp | APPExp of Exp * AtExp | HANDLEExp of Exp * Match
                  | RAISEExp of Exp | FNExp of Match
  and Match       = Match of Mrule * Match option
  and Mrule       = Mrule of Pat * Exp
  and Dec         = VALDec of TyVar list * ValBind | DATATYPEDec of DatBind
                  | EXCEPTIONDec of ExBind | SEQDec of Dec * Dec | EMPTYDec
  and ValBind     = PLAINValBind of Pat * Exp * ValBind option | RECValBind of ValBind
  and DatBind     = DatBind of TyVar list * TyCon * ConBind * DatBind option
  and ConBind     = ConBind of VId * Ty option * ConBind option
  and ExBind      = ExBind of VId * Ty option * ExBind option
  and AtPat       = WILDCARDAtPat | SCONAtPat of SCon | IDAtPat of LongVId
                  | RECORDAtPat of PatRow option | PARAtPat of Pat
  and PatRow      = DOTSPatRow | FIELDPatRow of Lab * Pat * PatRow option
  and Pat         = ATPat of AtPat | CONPat of LongVId * AtPat | COLONPat of Pat * Ty
                  | ASPat of VId * Ty option * Pat
  and Ty          = VARTy of TyVar | CONTy of Ty list * LongTyCon | ARROWTy of Ty * Ty | PARTy of Ty
  (* Modules, Figures 6-8, the slice N needs *)
  and StrExp      = STRUCTStrExp of StrDec | IDStrExp of LongStrId
                  | COLONStrExp of StrExp * SigExp | APPStrExp of FunId * StrExp
  and StrDec      = DECStrDec of Dec | STRUCTUREStrDec of StrBind
                  | SEQStrDec of StrDec * StrDec | EMPTYStrDec
  and StrBind     = StrBind of StrId * StrExp * StrBind option
  and SigExp      = SIGSigExp of Spec
  and Spec        = VALSpec of VId * Ty | TYPESpec of TyVar list * TyCon
                  | EQTYPESpec of TyVar list * TyCon | SEQSpec of Spec * Spec | EMPTYSpec
  and FunBind     = FunBind of FunId * StrId * SigExp * StrExp * FunBind option
  datatype TopDec = STRDECTopDec of StrDec | FUNDECTopDec of FunBind

  (* Printing phrases (for the trace only) *)
  fun ppLong (strids, x) = String.concatWith "." (strids @ [x])
  fun ppSCon (INTscon n) = Int.toString n
    | ppSCon (STRINGscon s) = "\"" ^ s ^ "\""
  fun ppTyVarSeq []  = ""
    | ppTyVarSeq [a] = a ^ " "
    | ppTyVarSeq tvs = "(" ^ String.concatWith ", " tvs ^ ") "
  fun opt f NONE = "" | opt f (SOME x) = f x

  fun ppAtExp (SCONAtExp sc) = ppSCon sc
    | ppAtExp (IDAtExp lv) = ppLong lv
    | ppAtExp (RECORDAtExp r) = "{" ^ opt ppExpRow r ^ "}"
    | ppAtExp (LETAtExp (d, e)) = "let " ^ ppDec d ^ " in " ^ ppExp e ^ " end"
    | ppAtExp (PARAtExp e) = "(" ^ ppExp e ^ ")"
  and ppExpRow (ExpRow (l, e, r)) = l ^ " = " ^ ppExp e ^ opt (fn r => ", " ^ ppExpRow r) r
  and ppExp (ATExp a) = ppAtExp a
    | ppExp (APPExp (e, a)) = ppExp e ^ " " ^ ppAtExp a
    | ppExp (HANDLEExp (e, m)) = ppExp e ^ " handle " ^ ppMatch m
    | ppExp (RAISEExp e) = "raise " ^ ppExp e
    | ppExp (FNExp m) = "fn " ^ ppMatch m
  and ppMatch (Match (mr, r)) = ppMrule mr ^ opt (fn m => " | " ^ ppMatch m) r
  and ppMrule (Mrule (p, e)) = ppPat p ^ " => " ^ ppExp e
  and ppDec (VALDec (tvs, vb)) = "val " ^ ppTyVarSeq tvs ^ ppValBind vb
    | ppDec (DATATYPEDec db) = "datatype " ^ ppDatBind db
    | ppDec (EXCEPTIONDec eb) = "exception " ^ ppExBind eb
    | ppDec (SEQDec (d1, d2)) = ppDec d1 ^ "; " ^ ppDec d2
    | ppDec EMPTYDec = ""
  and ppValBind (PLAINValBind (p, e, r)) = ppPat p ^ " = " ^ ppExp e ^ opt (fn r => " and " ^ ppValBind r) r
    | ppValBind (RECValBind vb) = "rec " ^ ppValBind vb
  and ppDatBind (DatBind (tvs, tc, cb, r)) = ppTyVarSeq tvs ^ tc ^ " = " ^ ppConBind cb ^ opt (fn r => " and " ^ ppDatBind r) r
  and ppConBind (ConBind (v, t, r)) = v ^ opt (fn t => " of " ^ ppTy t) t ^ opt (fn r => " | " ^ ppConBind r) r
  and ppExBind (ExBind (v, t, r)) = v ^ opt (fn t => " of " ^ ppTy t) t ^ opt (fn r => " and " ^ ppExBind r) r
  and ppAtPat WILDCARDAtPat = "_"
    | ppAtPat (SCONAtPat sc) = ppSCon sc
    | ppAtPat (IDAtPat lv) = ppLong lv
    | ppAtPat (RECORDAtPat r) = "{" ^ opt ppPatRow r ^ "}"
    | ppAtPat (PARAtPat p) = "(" ^ ppPat p ^ ")"
  and ppPatRow DOTSPatRow = "..."
    | ppPatRow (FIELDPatRow (l, p, r)) = l ^ " = " ^ ppPat p ^ opt (fn r => ", " ^ ppPatRow r) r
  and ppPat (ATPat a) = ppAtPat a
    | ppPat (CONPat (lv, a)) = ppLong lv ^ " " ^ ppAtPat a
    | ppPat (COLONPat (p, t)) = ppPat p ^ " : " ^ ppTy t
    | ppPat (ASPat (v, t, p)) = v ^ opt (fn t => " : " ^ ppTy t) t ^ " as " ^ ppPat p
  and ppTy (VARTy a) = a
    | ppTy (CONTy ([], lt)) = ppLong lt
    | ppTy (CONTy ([t], lt)) = ppTy t ^ " " ^ ppLong lt
    | ppTy (CONTy (ts, lt)) = "(" ^ String.concatWith ", " (List.map ppTy ts) ^ ") " ^ ppLong lt
    | ppTy (ARROWTy (a, b)) = ppTy a ^ " -> " ^ ppTy b
    | ppTy (PARTy t) = "(" ^ ppTy t ^ ")"
  and ppStrExp (STRUCTStrExp sd) = "struct " ^ ppStrDec sd ^ " end"
    | ppStrExp (IDStrExp ls) = ppLong ls
    | ppStrExp (COLONStrExp (se, sg)) = ppStrExp se ^ " : " ^ ppSigExp sg
    | ppStrExp (APPStrExp (f, se)) = f ^ " (" ^ ppStrExp se ^ ")"
  and ppStrDec (DECStrDec d) = ppDec d
    | ppStrDec (STRUCTUREStrDec sb) = "structure " ^ ppStrBind sb
    | ppStrDec (SEQStrDec (a, b)) = ppStrDec a ^ "; " ^ ppStrDec b
    | ppStrDec EMPTYStrDec = ""
  and ppStrBind (StrBind (s, se, r)) = s ^ " = " ^ ppStrExp se ^ opt (fn r => " and " ^ ppStrBind r) r
  and ppSigExp (SIGSigExp sp) = "sig " ^ ppSpec sp ^ " end"
  and ppSpec (VALSpec (v, t)) = "val " ^ v ^ " : " ^ ppTy t
    | ppSpec (TYPESpec (tvs, tc)) = "type " ^ ppTyVarSeq tvs ^ tc
    | ppSpec (EQTYPESpec (tvs, tc)) = "eqtype " ^ ppTyVarSeq tvs ^ tc
    | ppSpec (SEQSpec (a, b)) = ppSpec a ^ "; " ^ ppSpec b
    | ppSpec EMPTYSpec = ""
  and ppFunBind (FunBind (f, s, sg, se, r)) =
        f ^ " (" ^ s ^ " : " ^ ppSigExp sg ^ ") = " ^ ppStrExp se ^ opt (fn r => " and " ^ ppFunBind r) r

  fun cut s = if String.size s > 56 then String.substring (s, 0, 53) ^ "..." else s
end

(* --------------------------------------------------------------------- *)
(* Appendix A  Derived forms, as functions on the bare syntax               *)
(* (what HaMLet's DerivedFormsCore does at parse time)                     *)
(* --------------------------------------------------------------------- *)

structure Derived =
struct
  open Syntax
  fun id vid = ATExp (IDAtExp ([], vid))
  fun longid lv = ATExp (IDAtExp lv)
  fun int n = ATExp (SCONAtExp (INTscon n))
  fun str s = ATExp (SCONAtExp (STRINGscon s))
  fun atom e = PARAtExp e                                              (* ( exp ) *)
  fun app (e, a) = APPExp (e, a)
  fun pvar vid = ATPat (IDAtPat ([], vid))
  fun pcon (vid, ap) = CONPat (([], vid), ap)
  fun match ms =                                                       (* mrule1 | ... | mrulen *)
      let fun go [(p, e)] = Match (Mrule (p, e), NONE)
            | go ((p, e) :: r) = Match (Mrule (p, e), SOME (go r))
            | go [] = raise Fail "empty match"
      in go ms end
  fun tupleRow i [] = NONE
    | tupleRow i (e :: es) = SOME (ExpRow (Int.toString i, e, tupleRow (i + 1) es))
  fun tupleRowP i [] = NONE
    | tupleRowP i (p :: ps) = SOME (FIELDPatRow (Int.toString i, p, tupleRowP (i + 1) ps))
  fun TUPLE es = RECORDAtExp (tupleRow 1 es)                           (* (e1, ..., en) = {1 = e1, ..., n = en} *)
  fun TUPLEPat ps = RECORDAtPat (tupleRowP 1 ps)
  fun INFIX (e1, vid, e2) = APPExp (id vid, TUPLE [e1, e2])            (* exp1 vid exp2 = vid (exp1, exp2), Section 2.6 *)
  fun INFIXPat (p1, vid, p2) = CONPat (([], vid), TUPLEPat [p1, p2])
  fun CASE (exp, m) = APPExp (ATExp (PARAtExp (FNExp m)), PARAtExp exp)  (* case exp of match = (fn match)(exp) *)
  fun IF (e1, e2, e3) = CASE (e1, match [(pvar "true", e2), (pvar "false", e3)])
  fun SEQ (e1, e2) = CASE (e1, match [(ATPat WILDCARDAtPat, e2)])      (* (e1; e2) *)
  fun FUN (f, pat, body) =                                             (* fun f pat = exp, one clause: val rec f = fn pat => exp *)
      VALDec ([], RECValBind (PLAINValBind (pvar f, FNExp (match [(pat, body)]), NONE)))
  fun LIST es = List.foldr (fn (e, l) => INFIX (e, "::", l)) (id "nil") es
  fun VAL (pat, exp) = VALDec ([], PLAINValBind (pat, exp, NONE))
  fun DECS ds = List.foldr (fn (d, acc) => SEQDec (d, acc)) EMPTYDec ds
  fun STRDECS ds = List.foldr (fn (d, acc) => SEQStrDec (d, acc)) EMPTYStrDec ds
  fun SPECS ss = List.foldr (fn (s, acc) => SEQSpec (s, acc)) EMPTYSpec ss
  fun tycon name = CONTy ([], ([], name))
end

(* --------------------------------------------------------------------- *)
(* 4.2 / 5.1  Semantic objects of the static semantics (Figures 10, 11)     *)
(* --------------------------------------------------------------------- *)

structure StatObj =
struct
  open Syntax
  structure IS = IdStatus

  type TyVar = string                                                  (* 'a, ''a: equality is the spelling *)
  fun admitsEqualityTyVar a = String.isPrefix "''" a
  type TyName = {stamp : int, tycon : string, arity : int, equality : bool ref}   (* [t], Section 4.1 *)
  fun eqTyName (t1 : TyName, t2 : TyName) = #stamp t1 = #stamp t2
  val tyNameCounter = ref 0
  fun freshTyName (tycon, arity, equality) : TyName =
      ( tyNameCounter := !tyNameCounter + 1
      ; {stamp = !tyNameCounter, tycon = tycon, arity = arity, equality = ref equality} )
  val initialStamps = ref 0
  fun showTyName (t : TyName) =
      if #stamp t <= !initialStamps then #tycon t else #tycon t ^ "/" ^ Int.toString (#stamp t)

  datatype Type' =                                                     (* [tau] *)
      TyVar    of TyVar
    | RowType  of (Lab * Type) list                                    (* sorted by label *)
    | FunType  of Type * Type
    | ConsType of Type list * TyName
    | Undet    of {stamp : int, eq : bool}                             (* a unification variable *)
    | Det      of Type                                                 (* a solved one: a forward link *)
  withtype Type = Type' ref

  type RowType    = (Lab * Type) list                                  (* [rho] *)
  type TypeFcn    = TyVar list * Type                                  (* [theta] *)
  type TypeScheme = TyVar list * Type                                  (* [sigma] *)
  type ValStr     = TypeScheme * IS.t
  type ValEnv     = ValStr Map.map                                     (* [VE] *)
  type TyStr      = TypeFcn * ValEnv
  type TyEnv      = TyStr Map.map                                      (* [TE] *)
  datatype Env    = Env of Env Map.map * TyEnv * ValEnv                (* [E] = SE, TE, VE *)
  type StrEnv     = Env Map.map
  type TyNameSet  = TyName list                                        (* [T] *)
  type TyVarSet   = TyVar list                                         (* [U] *)
  type Context    = {T : TyNameSet, U : TyVarSet, E : Env}             (* [C] *)
  type Sig        = TyNameSet * Env                                    (* [Sigma] = (T)E *)
  type FunSig     = TyNameSet * (Env * Sig)                            (* [Phi] = (T)(E, (T')E') *)
  type Basis      = {T : TyNameSet, F : FunSig Map.map, G : Sig Map.map, E : Env}   (* [B] *)
  type Realisation = (TyName * TypeFcn) list                           (* [phi], Section 5.2 *)

  (* Type-name sets *)
  val memTN = Set.mem eqTyName   val unionTN = Set.union eqTyName   val diffTN = Set.diff eqTyName
  val subsetTN = Set.subset eqTyName   val disjointTN = Set.disjoint eqTyName   val addTN = Set.add eqTyName
  fun showT T = "{" ^ String.concatWith "," (List.map showTyName T) ^ "}"

  (* Unification variables *)
  val undetCounter = ref 0
  fun guess eq = (undetCounter := !undetCounter + 1; ref (Undet {stamp = !undetCounter, eq = eq}))
  fun deref (t as ref (Det t')) = deref t'
    | deref t = t

  (* Rows *)
  fun labLess (a, b) =
      case (Int.fromString a, Int.fromString b) of
        (SOME i, SOME j) => i < j | (SOME _, NONE) => true | (NONE, SOME _) => false | _ => a < b
  fun insertRow ([], lab, tau) = [(lab, tau)]
    | insertRow ((l, t) :: r, lab, tau) =
        if l = lab then (lab, tau) :: r
        else if labLess (lab, l) then (lab, tau) :: (l, t) :: r
        else (l, t) :: insertRow (r, lab, tau)
  fun isTuple rho = let fun go (_, []) = true
                          | go (i, (l, _) :: r) = l = Int.toString i andalso go (i + 1, r)
                    in List.length rho >= 2 andalso go (1, rho) end

  (* Constructors *)
  fun tyvar a = ref (TyVar a)
  fun fnT (a, b) = ref (FunType (a, b))
  fun consType (ts, t) = ref (ConsType (ts, t))
  fun rowT rho = ref (RowType rho)
  fun tupleT ts = rowT (List.foldl (fn ((i, t), rho) => insertRow (rho, Int.toString i, t)) []
                          (ListPair.zip (List.tabulate (List.length ts, fn i => i + 1), ts)))

  (* The initial type names (Appendix C) *)
  val tInt    = freshTyName ("int", 0, true)
  val tString = freshTyName ("string", 0, true)
  val tBool   = freshTyName ("bool", 0, true)
  val tList   = freshTyName ("list", 1, true)
  val tRef    = freshTyName ("ref", 1, true)
  val tExn    = freshTyName ("exn", 0, false)
  val tUnit   = freshTyName ("unit", 0, true)
  val tauInt = consType ([], tInt)   val tauString = consType ([], tString)
  val tauBool = consType ([], tBool) val tauExn = consType ([], tExn)
  val tauUnit = rowT []
  fun tauList t = consType ([t], tList)
  fun tauRef t = consType ([t], tRef)

  (* Printing *)
  fun showType tau =
      case !(deref tau) of
        TyVar a => a
      | Undet {stamp, eq} => (if eq then "''_" else "'_") ^ Int.toString stamp
      | RowType [] => "unit"
      | RowType rho =>
          if isTuple rho then String.concatWith " * " (List.map (showArg o #2) rho)
          else "{" ^ String.concatWith ", " (List.map (fn (l, t) => l ^ " : " ^ showType t) rho) ^ "}"
      | FunType (a, b) => showArg a ^ " -> " ^ showType b
      | ConsType ([], t) => showTyName t
      | ConsType ([t1], t) => showArg t1 ^ " " ^ showTyName t
      | ConsType (ts, t) => "(" ^ String.concatWith ", " (List.map showType ts) ^ ") " ^ showTyName t
      | Det _ => raise Fail "deref"
  and showArg tau =
      case !(deref tau) of
        FunType _ => "(" ^ showType tau ^ ")"
      | RowType rho => if isTuple rho then "(" ^ showType tau ^ ")" else showType tau
      | _ => showType tau
  fun showScheme ([], tau) = showType tau
    | showScheme (alphas, tau) = "forall " ^ String.concatWith " " alphas ^ ". " ^ showType tau
  fun showTypeFcn ([], tau) = showType tau
    | showTypeFcn (alphas, tau) = "Lambda " ^ String.concatWith " " alphas ^ ". " ^ showType tau
  fun showVE VE =
      "{" ^ String.concatWith ", "
        (List.map (fn (vid, (sigma, is)) =>
                      vid ^ " : " ^ showScheme sigma ^ (case is of IS.v => "" | _ => " (" ^ IS.toString is ^ ")"))
                  (Map.entries VE)) ^ "}"
  fun showTE TE =
      "{" ^ String.concatWith ", "
        (List.map (fn (tycon, ((alphas, tau), VE)) =>
                      tycon ^ " |-> " ^ showTypeFcn (alphas, tau) ^ (if Map.isEmpty VE then "" else " " ^ showVE VE))
                  (Map.entries TE)) ^ "}"
  fun showEnv (Env (SE, TE, VE)) =
      String.concatWith "; "
        (List.filter (fn s => s <> "")
          [ if Map.isEmpty SE then "" else "SE " ^ "{" ^ String.concatWith ", " (List.map (fn (s, E) => s ^ " |-> " ^ showEnv E) (Map.entries SE)) ^ "}"
          , if Map.isEmpty TE then "" else "TE " ^ showTE TE
          , if Map.isEmpty VE then "" else "VE " ^ showVE VE ])
  fun showEnvE E = let val s = showEnv E in if s = "" then "{}" else s end

  (* Free type variables, unification variables, type names [Section 4.2] *)
  fun tyvarsType tau =
      case !(deref tau) of
        TyVar a => [a] | Undet _ => [] | Det _ => []
      | RowType rho => Set.unions op= (List.map (tyvarsType o #2) rho)
      | FunType (a, b) => Set.union op= (tyvarsType a, tyvarsType b)
      | ConsType (ts, _) => Set.unions op= (List.map tyvarsType ts)
  fun tyvarsScheme (alphas, tau) = Set.diff op= (tyvarsType tau, alphas)
  fun tyvarsVE VE = Map.foldl (fn ((_, (sigma, _)), acc) => Set.union op= (tyvarsScheme sigma, acc)) [] VE
  fun tyvarsTE TE = Map.foldl (fn ((_, (theta, VE)), acc) => Set.union op= (Set.union op= (tyvarsScheme theta, tyvarsVE VE), acc)) [] TE
  fun tyvarsE (Env (SE, TE, VE)) =
      Set.unions op= [Map.foldl (fn ((_, E), acc) => Set.union op= (tyvarsE E, acc)) [] SE, tyvarsTE TE, tyvarsVE VE]

  fun undetType tau =                                                  (* the unification variables, with their cells *)
      case !(deref tau) of
        Undet {stamp, ...} => [(stamp, deref tau)]
      | TyVar _ => [] | Det _ => []
      | RowType rho => List.concat (List.map (undetType o #2) rho)
      | FunType (a, b) => undetType a @ undetType b
      | ConsType (ts, _) => List.concat (List.map undetType ts)
  fun undetVE VE = Map.foldl (fn ((_, ((_, tau), _)), acc) => undetType tau @ acc) [] VE
  fun undetTE TE = Map.foldl (fn ((_, ((_, tau), VE)), acc) => undetType tau @ undetVE VE @ acc) [] TE
  fun undetE (Env (SE, TE, VE)) = Map.foldl (fn ((_, E), acc) => undetE E @ acc) [] SE @ undetTE TE @ undetVE VE

  fun tynamesType tau =
      case !(deref tau) of
        TyVar _ => [] | Undet _ => [] | Det _ => []
      | RowType rho => Set.unions eqTyName (List.map (tynamesType o #2) rho)
      | FunType (a, b) => unionTN (tynamesType a, tynamesType b)
      | ConsType (ts, t) => addTN (Set.unions eqTyName (List.map tynamesType ts), t)
  fun tynamesVE VE = Map.foldl (fn ((_, ((_, tau), _)), acc) => unionTN (tynamesType tau, acc)) [] VE
  fun tynamesTE TE = Map.foldl (fn ((_, ((_, tau), VE)), acc) => unionTN (unionTN (tynamesType tau, tynamesVE VE), acc)) [] TE
  fun tynamesE (Env (SE, TE, VE)) =
      unionTN (Map.foldl (fn ((_, E), acc) => unionTN (tynamesE E, acc)) [] SE, unionTN (tynamesTE TE, tynamesVE VE))

  (* Equality types [Section 4.4] *)
  fun admitsEquality tau =
      case !(deref tau) of
        TyVar a => admitsEqualityTyVar a
      | Undet {eq, ...} => eq
      | RowType rho => List.all (admitsEquality o #2) rho
      | FunType _ => false
      | ConsType (ts, t) => eqTyName (t, tRef) orelse (!(#equality t) andalso List.all admitsEquality ts)
      | Det _ => raise Fail "deref"

  (* Substitution of type variables (copying; unification variables stay shared) *)
  fun substTyVars [] tau = tau
    | substTyVars sub tau =
        let fun go t =
                case !(deref t) of
                  TyVar a => (case List.find (fn (a', _) => a' = a) sub of SOME (_, t') => t' | NONE => deref t)
                | RowType rho => rowT (List.map (fn (l, t) => (l, go t)) rho)
                | FunType (a, b) => fnT (go a, go b)
                | ConsType (ts, n) => consType (List.map go ts, n)
                | Undet _ => deref t
                | Det _ => raise Fail "deref"
        in go tau end

  (* Instantiation sigma > tau [Section 4.5]: the bound variables become fresh unification variables *)
  fun instance (alphas, tau) =
      substTyVars (List.map (fn a => (a, guess (admitsEqualityTyVar a))) alphas) tau

  (* Application of a type function tau^(k) theta [Section 4.4] *)
  fun applyTypeFcn (taus, (alphas, tau)) =
      ( check (List.length taus = List.length alphas, "arity mismatch in type application")
      ; substTyVars (ListPair.zip (alphas, taus)) tau )
  (* "Lambda alpha^(k).tau admits equality if, when alpha^(k) are chosen to admit equality, tau does" *)
  fun admitsEqualityFcn (alphas, tau) =
      admitsEquality (substTyVars (List.map (fn a => (a, tyvar ("''" ^ a))) alphas) tau)
  fun tynameOfType tau = case !(deref tau) of ConsType (_, t) => t | _ => raise Error "not a type name"

  (* Unification: how `tau = tau'` between premises is solved *)
  exception Unify
  fun occurs (z, t) =
      case !(deref t) of
        Undet {stamp, ...} => stamp = z
      | TyVar _ => false | Det _ => false
      | RowType rho => List.exists (fn (_, t) => occurs (z, t)) rho
      | FunType (a, b) => occurs (z, a) orelse occurs (z, b)
      | ConsType (ts, _) => List.exists (fn t => occurs (z, t)) ts
  fun makeEquality t =                                                 (* force t to admit equality *)
      let val t = deref t in
        case !t of
          Undet {stamp, eq = false} => t := Undet {stamp = stamp, eq = true}
        | Undet _ => ()
        | TyVar a => if admitsEqualityTyVar a then () else raise Unify
        | RowType rho => List.app (makeEquality o #2) rho
        | FunType _ => raise Unify
        | ConsType (ts, tn) =>
            if eqTyName (tn, tRef) then () else if !(#equality tn) then List.app makeEquality ts else raise Unify
        | Det _ => raise Fail "deref"
      end
  fun unify (t1, t2) =
      let val t1 = deref t1 and t2 = deref t2 in
        if t1 = t2 then () else
        case (!t1, !t2) of
          (Undet {stamp, eq}, _) => bind (t1, stamp, eq, t2)
        | (_, Undet {stamp, eq}) => bind (t2, stamp, eq, t1)
        | (TyVar a, TyVar b) => if a = b then () else raise Unify
        | (FunType (a1, b1), FunType (a2, b2)) => (unify (a1, a2); unify (b1, b2))
        | (RowType r1, RowType r2) =>
            if List.map #1 r1 = List.map #1 r2 then ListPair.app (fn ((_, a), (_, b)) => unify (a, b)) (r1, r2)
            else raise Unify
        | (ConsType (ts1, n1), ConsType (ts2, n2)) =>
            if eqTyName (n1, n2) then ListPair.app unify (ts1, ts2) else raise Unify
        | _ => raise Unify
      end
  and bind (v, z, eq, t) =
      ( if occurs (z, t) then raise Unify else ()
      ; if eq then makeEquality t else ()
      ; v := Det t )
  fun unifyOr msg (a, b) = unify (a, b) handle Unify => raise Error (msg ^ ": " ^ showType a ^ " vs " ^ showType b)

  (* Structural equality of solved types; equality of type functions, schemes *)
  fun typeEquals (a, b) =
      let val a = deref a and b = deref b in
        a = b orelse
        (case (!a, !b) of
           (TyVar x, TyVar y) => x = y
         | (Undet {stamp = i, ...}, Undet {stamp = j, ...}) => i = j
         | (RowType r1, RowType r2) =>
             List.length r1 = List.length r2 andalso
             ListPair.all (fn ((l1, t1), (l2, t2)) => l1 = l2 andalso typeEquals (t1, t2)) (r1, r2)
         | (FunType (a1, b1), FunType (a2, b2)) => typeEquals (a1, a2) andalso typeEquals (b1, b2)
         | (ConsType (ts1, t1), ConsType (ts2, t2)) => eqTyName (t1, t2) andalso ListPair.all typeEquals (ts1, ts2)
         | _ => false)
      end
  fun tyfcnEquals ((as1, t1), (as2, t2)) =
      List.length as1 = List.length as2 andalso
      let val rigid = List.tabulate (List.length as1, fn i => tyvar ("'#" ^ Int.toString i))
      in typeEquals (substTyVars (ListPair.zip (as1, rigid)) t1, substTyVars (ListPair.zip (as2, rigid)) t2) end
  fun generalises (sigma1, (alphas2, tau2)) =                          (* sigma1 > sigma2 [Section 4.5] *)
      (unify (instance sigma1, tau2); true) handle Unify => false

  (* Environments [Section 4.3] *)
  val emptyE = Env (Map.empty, Map.empty, Map.empty)
  fun fromVE VE = Env (Map.empty, Map.empty, VE)
  fun fromTE TE = Env (Map.empty, TE, Map.empty)
  fun fromVEandTE (VE, TE) = Env (Map.empty, TE, VE)
  fun fromSE SE = Env (SE, Map.empty, Map.empty)
  fun plusE (Env (SE1, TE1, VE1), Env (SE2, TE2, VE2)) =
      Env (Map.plus (SE1, SE2), Map.plus (TE1, TE2), Map.plus (VE1, VE2))
  fun SEof (Env (SE, _, _)) = SE
  fun TEof (Env (_, TE, _)) = TE
  fun VEof (Env (_, _, VE)) = VE
  fun findLongStrIdE (E, ([], strid)) = Map.find (SEof E, strid)
    | findLongStrIdE (E, (s :: ss, strid)) =
        (case Map.find (SEof E, s) of SOME E' => findLongStrIdE (E', (ss, strid)) | NONE => NONE)
  fun findLongVIdE (E, ([], vid)) = Map.find (VEof E, vid)
    | findLongVIdE (E, (s :: ss, vid)) =
        (case Map.find (SEof E, s) of SOME E' => findLongVIdE (E', (ss, vid)) | NONE => NONE)
  fun findLongTyConE (E, ([], tycon)) = Map.find (TEof E, tycon)
    | findLongTyConE (E, (s :: ss, tycon)) =
        (case Map.find (SEof E, s) of SOME E' => findLongTyConE (E', (ss, tycon)) | NONE => NONE)
  fun veEquals (VE1, VE2) =
      Map.dom VE1 = Map.dom VE2 andalso
      Map.all (fn (vid, (sigma2, is2)) =>
                 case Map.find (VE1, vid) of
                   SOME (sigma1, is1) => is1 = is2 andalso generalises (sigma1, sigma2) andalso generalises (sigma2, sigma1)
                 | NONE => false) VE2

  (* Contexts [Section 4.3] *)
  fun Tof (C : Context) = #T C
  fun Uof (C : Context) = #U C
  fun Eof (C : Context) = #E C
  fun plusVE (C : Context, VE) : Context = {T = #T C, U = #U C, E = plusE (#E C, fromVE VE)}
  fun plusU (C : Context, U) : Context = {T = #T C, U = Set.union op= (#U C, U), E = #E C}
  fun oplusE (C : Context, E') : Context = {T = unionTN (#T C, tynamesE E'), U = #U C, E = plusE (#E C, E')}
  fun oplusTE (C, TE) = oplusE (C, fromTE TE)
  fun tyvarsC (C : Context) = Set.union op= (#U C, tyvarsE (#E C))
  fun findVId (C : Context, vid) = Map.find (VEof (#E C), vid)

  (* Bases [Section 5.1] *)
  fun Cof (B : Basis) : Context = {T = #T B, U = [], E = #E B}
  fun oplusEB (B : Basis, E') : Basis = {T = unionTN (#T B, tynamesE E'), F = #F B, G = #G B, E = plusE (#E B, E')}
  fun oplusSEB (B, SE) = oplusEB (B, fromSE SE)
  fun plusTB (B : Basis, T) : Basis = {T = unionTN (#T B, T), F = #F B, G = #G B, E = #E B}
  fun plusFB (B : Basis, F) : Basis = {T = #T B, F = Map.plus (#F B, F), G = #G B, E = #E B}

  (* Realisation [Section 5.2] *)
  fun findRealisation (phi : Realisation, t) = Option.map #2 (List.find (fn (t', _) => eqTyName (t, t')) phi)
  fun realiseType phi tau =
      case !(deref tau) of
        TyVar _ => deref tau | Undet _ => deref tau | Det _ => raise Fail "deref"
      | RowType rho => rowT (List.map (fn (l, t) => (l, realiseType phi t)) rho)
      | FunType (a, b) => fnT (realiseType phi a, realiseType phi b)
      | ConsType (ts, t) =>
          let val ts' = List.map (realiseType phi) ts
          in case findRealisation (phi, t) of SOME theta => applyTypeFcn (ts', theta) | NONE => consType (ts', t) end
  fun realiseScheme phi (alphas, tau) = (alphas, realiseType phi tau)
  fun realiseVE phi VE = Map.map (fn (sigma, is) => (realiseScheme phi sigma, is)) VE
  fun realiseTE phi TE = Map.map (fn (theta, VE) => (realiseScheme phi theta, realiseVE phi VE)) TE
  fun realiseE phi (Env (SE, TE, VE)) = Env (Map.map (realiseE phi) SE, realiseTE phi TE, realiseVE phi VE)

  (* Enrichment E1 > E2 [Section 5.11] *)
  fun enriches (Env (SE1, TE1, VE1), Env (SE2, TE2, VE2)) =
      Map.all (fn (strid, E2) => case Map.find (SE1, strid) of SOME E1 => enriches (E1, E2) | NONE => false) SE2
      andalso
      Map.all (fn (tycon, (theta2, VE2')) =>
                 case Map.find (TE1, tycon) of
                   SOME (theta1, VE1') => tyfcnEquals (theta1, theta2) andalso (Map.isEmpty VE2' orelse veEquals (VE1', VE2'))
                 | NONE => false) TE2
      andalso
      Map.all (fn (vid, (sigma2, is2)) =>
                 case Map.find (VE1, vid) of
                   SOME (sigma1, is1) => generalises (sigma1, sigma2) andalso (is1 = is2 orelse is2 = IS.v)
                 | NONE => false) VE2

  (* Signature matching, Sigma >= E' and E > E' [Section 5.12], HaMLet's Sig.match *)
  exception SigMatch
  fun matchTE (TE', TE, phi, T) =
      Map.foldl (fn ((tycon, ((alphas, tau), VE)), phi) =>
                   case Map.find (TE', tycon) of
                     NONE => raise SigMatch
                   | SOME (theta', VE') =>
                       (case !(deref tau) of
                          ConsType (_, t) =>
                            if memTN (t, T) andalso not (Option.isSome (findRealisation (phi, t))) then
                              ( if #arity t <> List.length (#1 theta') then raise SigMatch else ()
                              ; if !(#equality t) andalso not (admitsEqualityFcn theta') then raise SigMatch else ()
                              ; (t, theta') :: phi )
                            else phi
                        | _ => phi)) phi TE
  fun matchSE (SE', SE, phi, T) =
      Map.foldl (fn ((strid, E), phi) =>
                   case Map.find (SE', strid) of NONE => raise SigMatch | SOME E' => matchE (E', E, phi, T)) phi SE
  and matchE (Env (SE', TE', VE'), Env (SE, TE, VE), phi, T) = matchSE (SE', SE, matchTE (TE', TE, phi, T), T)
  fun sigMatch (E', (T, E)) =
      let val phi = matchE (E', E, [], T)
          val Eminus = realiseE phi E
      in if enriches (E', Eminus) then (Eminus, phi) else raise SigMatch end
  fun sigRename (T, E) =                                               (* fresh names for the bound ones *)
      let val phi = List.map (fn t =>
                      let val alphas = List.tabulate (#arity t, fn i => "'a" ^ Int.toString i)
                      in (t, (alphas, consType (List.map tyvar alphas, freshTyName (#tycon t, #arity t, !(#equality t))))) end) T
      in (List.map (fn (_, (_, tau)) => tynameOfType tau) phi, realiseE phi E) end
  fun showRealisation phi =
      "{" ^ String.concatWith ", " (List.map (fn (t, theta) => showTyName t ^ " |-> " ^ showScheme theta) phi) ^ "}"

  (* Closure [Section 4.8] *)
  val inventCounter = ref 0
  fun inventTyVar (eq, avoid) =
      let fun name i = (if eq then "''" else "'") ^ str (chr (ord #"a" + i mod 26)) ^ (if i >= 26 then Int.toString (i div 26) else "")
          fun go i = let val a = name i in if Set.mem op= (a, avoid) then go (i + 1) else a end
      in go 0 end
  fun ClosScheme tau = (tyvarsType tau, tau)                           (* Clos tau, no context: rule 28 *)
  fun ClosVE VE = Map.map (fn ((_, tau), is) => (ClosScheme tau, is)) VE
end

(* --------------------------------------------------------------------- *)
(* 6.2 / 6.3 / 7.2  Semantic objects of the dynamic semantics (Fig. 13, 14) *)
(* --------------------------------------------------------------------- *)

structure DynObj =
struct
  open Syntax
  structure IS = IdStatus

  type Addr   = int                                                    (* [a] *)
  type ExName = {stamp : int, name : string}                           (* [en] *)
  type BasVal = string                                                 (* [b] *)
  datatype SVal = INT of int | STRING of string                        (* [sv] *)

  datatype Val =                                                       (* [v] *)
      Assign                                                           (* := *)
    | SVal       of SVal
    | BasVal     of BasVal
    | VId        of VId                                                (* ref is VId "ref" *)
    | VIdVal     of VId * Val
    | ExVal      of ExVal
    | Record     of (Lab * Val) list                                   (* [r], sorted by label *)
    | Addr       of Addr
    | FcnClosure of Match * Env * ValEnv
  and ExVal =                                                          (* [e] *)
      ExName    of ExName
    | ExNameVal of ExName * Val
  and Env = Env of Env Map.map * ValEnv Map.map * ValEnv               (* [E] = SE, TE, VE *)
  withtype ValEnv = (Val * IS.t) Map.map                               (* [VE] *)

  type State = {mem : (Addr * Val) list, ens : ExName list}            (* [s] = mem, ens *)
  exception Pack of ExVal * State                                      (* [p]: a packet, carrying the state it left *)
  datatype 'a orFAIL = RES of 'a | FAIL                                (* the book's VE/FAIL, v'/FAIL *)

  (* Interfaces [Section 7.2] *)
  datatype Int = Int of Int Map.map * IS.t Map.map Map.map * IS.t Map.map   (* [I] = SI, TI, VI *)
  datatype Basis = Basis of {F : FunctorClosure Map.map, G : Int Map.map, E : Env}   (* [B] *)
  withtype FunctorClosure = (StrId * Int) * StrExp * Basis

  (* Exception names and addresses: new ones are read off the state *)
  fun eqExName (a : ExName, b : ExName) = #stamp a = #stamp b
  fun freshExName (s : State, name) : ExName =                         (* en notin ens of s *)
      {stamp = 1 + List.foldl (fn (en, m) => Int.max (#stamp en, m)) 0 (#ens s), name = name}
  fun freshAddr (s : State) : Addr =                                   (* a notin Dom (mem of s) *)
      1 + List.foldl (fn ((a, _), m) => Int.max (a, m)) 0 (#mem s)
  fun insertAddr (s : State, a, v) : State =                           (* s + {a |-> v} *)
      {mem = (a, v) :: List.filter (fn (a', _) => a' <> a) (#mem s), ens = #ens s}
  fun insertExName (s : State, en) : State = {mem = #mem s, ens = en :: #ens s}   (* s + {en} *)
  fun findAddr (s : State, a) = Option.map #2 (List.find (fn (a', _) => a' = a) (#mem s))

  (* Environments [Section 6.3] *)
  val emptyE = Env (Map.empty, Map.empty, Map.empty)
  fun fromVE VE = Env (Map.empty, Map.empty, VE)
  fun fromVEandTE (VE, TE) = Env (Map.empty, TE, VE)
  fun fromSE SE = Env (SE, Map.empty, Map.empty)
  fun plusE (Env (SE1, TE1, VE1), Env (SE2, TE2, VE2)) =
      Env (Map.plus (SE1, SE2), Map.plus (TE1, TE2), Map.plus (VE1, VE2))
  fun plusVE (E, VE) = plusE (E, fromVE VE)
  fun SEof (Env (SE, _, _)) = SE
  fun VEof (Env (_, _, VE)) = VE
  fun findLongStrIdE (E, ([], strid)) = Map.find (SEof E, strid)
    | findLongStrIdE (E, (s :: ss, strid)) =
        (case Map.find (SEof E, s) of SOME E' => findLongStrIdE (E', (ss, strid)) | NONE => NONE)
  fun findLongVIdE (E, ([], vid)) = Map.find (VEof E, vid)
    | findLongVIdE (E, (s :: ss, vid)) =
        (case Map.find (SEof E, s) of SOME E' => findLongVIdE (E', (ss, vid)) | NONE => NONE)
  fun Eof (Basis {E, ...}) = E
  fun plusEB (Basis {F, G, E}, E') = Basis {F = F, G = G, E = plusE (E, E')}
  fun plusSEB (B, SE) = plusEB (B, fromSE SE)
  fun plusFB (Basis {F, G, E}, F') = Basis {F = Map.plus (F, F'), G = G, E = E}

  (* Unrolling Rec VE [Section 6.6] *)
  fun Rec VE =
      Map.map (fn (FcnClosure (match', E', VE'), IS.v) => (FcnClosure (match', E', VE), IS.v)
                | valstr => valstr) VE

  (* Interfaces: Inter and cutdown [Section 7.2] *)
  fun Inter (Env (SE, TE, VE)) = Int (Map.map Inter SE, Map.map (Map.map #2) TE, Map.map #2 VE)
  fun cutdown (Env (SE, TE, VE), Int (SI, TI, VI)) =                   (* E |> I *)
      Env ( Map.foldl (fn ((strid, I), SE') => case Map.find (SE, strid) of SOME E => Map.insert (SE', strid, cutdown (E, I)) | NONE => SE') Map.empty SI
          , Map.foldl (fn ((tycon, VI'), TE') => case Map.find (TE, tycon) of SOME VE' => Map.insert (TE', tycon, cutdownVE (VE', VI')) | NONE => TE') Map.empty TI
          , cutdownVE (VE, VI) )
  and cutdownVE (VE, VI) =
      Map.foldl (fn ((vid, is), VE') => case Map.find (VE, vid) of SOME (v, _) => Map.insert (VE', vid, (v, is)) | NONE => VE') Map.empty VI
  val emptyI = Int (Map.empty, Map.empty, Map.empty)
  fun plusI (Int (a1, b1, c1), Int (a2, b2, c2)) = Int (Map.plus (a1, a2), Map.plus (b1, b2), Map.plus (c1, c2))
  fun fromVI VI = Int (Map.empty, Map.empty, VI)
  fun fromTI TI = Int (Map.empty, TI, Map.empty)

  (* Printing *)
  fun showVal v =
      case v of
        Assign => ":="
      | SVal (INT n) => Int.toString n
      | SVal (STRING s) => "\"" ^ s ^ "\""
      | BasVal b => b
      | VId vid => vid
      | VIdVal (vid, v) => vid ^ " " ^ showArgVal v
      | ExVal e => showExVal e
      | Record [] => "()"
      | Record r =>
          if StatObj.isTuple (List.map (fn (l, _) => (l, StatObj.tauUnit)) r) then
            "(" ^ String.concatWith ", " (List.map (showVal o #2) r) ^ ")"
          else "{" ^ String.concatWith ", " (List.map (fn (l, v) => l ^ " = " ^ showVal v) r) ^ "}"
      | Addr a => "a" ^ Int.toString a
      | FcnClosure (m, _, VE) => "(fn " ^ cut (ppMatch m) ^ ", E, " ^ (if Map.isEmpty VE then "{}" else "VE") ^ ")"
  and showArgVal (v as VIdVal _) = "(" ^ showVal v ^ ")"
    | showArgVal (v as ExVal (ExNameVal _)) = "(" ^ showVal v ^ ")"
    | showArgVal v = showVal v
  and showExVal (ExName en) = #name en
    | showExVal (ExNameVal (en, v)) = #name en ^ " " ^ showArgVal v
  fun showPack e = "[" ^ showExVal e ^ "]"
  fun showVE VE =
      "{" ^ String.concatWith ", "
        (List.map (fn (vid, (v, is)) => vid ^ " = " ^ showVal v ^ (case is of IS.v => "" | _ => " (" ^ IS.toString is ^ ")"))
                  (Map.entries VE)) ^ "}"
  fun showEnv (Env (SE, TE, VE)) =
      String.concatWith "; "
        (List.filter (fn s => s <> "")
          [ if Map.isEmpty SE then "" else "SE {" ^ String.concatWith ", " (List.map (fn (s, E) => s ^ " |-> " ^ showEnv E) (Map.entries SE)) ^ "}"
          , if Map.isEmpty TE then "" else "TE {" ^ String.concatWith ", " (List.map (fn (t, VE) => t ^ " |-> " ^ showVE VE) (Map.entries TE)) ^ "}"
          , if Map.isEmpty VE then "" else "VE " ^ showVE VE ])
  fun showEnvE E = let val s = showEnv E in if s = "" then "{}" else s end
  fun showState (s : State) =
      "s(mem={" ^ String.concatWith "," (List.map (fn (a, v) => "a" ^ Int.toString a ^ "|->" ^ showVal v) (rev (#mem s)))
      ^ "}, ens={" ^ String.concatWith "," (List.map #name (rev (#ens s))) ^ "})"
  fun showInt (Int (SI, TI, VI)) =
      "(SI " ^ String.concatWith "," (Map.dom SI) ^ "; TI " ^ String.concatWith "," (Map.dom TI) ^ "; VI " ^ String.concatWith "," (Map.dom VI) ^ ")"

  val _ = Trace.showExn := (fn Pack (e, s') => "=> " ^ showPack e ^ ", " ^ showState s' ^ "   (exception convention)"
                             | Error msg => "does not apply: " ^ msg
                             | ex => "does not apply: " ^ General.exnName ex)

  (* Equality of values (for = and for rules 133/136) *)
  fun equal (SVal a, SVal b) = a = b
    | equal (VId a, VId b) = a = b
    | equal (VIdVal (a, v), VIdVal (b, w)) = a = b andalso equal (v, w)
    | equal (ExVal (ExName a), ExVal (ExName b)) = eqExName (a, b)
    | equal (ExVal (ExNameVal (a, v)), ExVal (ExNameVal (b, w))) = eqExName (a, b) andalso equal (v, w)
    | equal (Record r1, Record r2) =
        List.length r1 = List.length r2 andalso ListPair.all (fn ((l1, v1), (l2, v2)) => l1 = l2 andalso equal (v1, v2)) (r1, r2)
    | equal (Addr a, Addr b) = a = b
    | equal (Assign, Assign) = true
    | equal (BasVal a, BasVal b) = a = b
    | equal (FcnClosure _, _) = raise Error "runtime type error: equality on a closure"
    | equal _ = false

  (* APPLY(b, v) [Section 6.4]; the state is passed because the result may be a packet p *)
  fun boolVal true = VId "true" | boolVal false = VId "false"
  fun APPLY (s : State) (b, v) =
      case (b, v) of
        ("=", Record [(_, v1), (_, v2)]) => boolVal (equal (v1, v2))
      | ("+", Record [(_, SVal (INT i)), (_, SVal (INT j))]) => SVal (INT (i + j))
      | ("-", Record [(_, SVal (INT i)), (_, SVal (INT j))]) => SVal (INT (i - j))
      | ("*", Record [(_, SVal (INT i)), (_, SVal (INT j))]) => SVal (INT (i * j))
      | ("<", Record [(_, SVal (INT i)), (_, SVal (INT j))]) => boolVal (i < j)
      | ("^", Record [(_, SVal (STRING a)), (_, SVal (STRING b))]) => SVal (STRING (a ^ b))
      | ("print", SVal (STRING a)) => (print a; Record [])
      | ("Int.toString", SVal (INT i)) => SVal (STRING (Int.toString i))
      | _ => raise Error ("runtime type error: APPLY " ^ b ^ " " ^ showVal v)
end

(* --------------------------------------------------------------------- *)
(* 4.10  Inference rules of the static semantics for the Core                *)
(* --------------------------------------------------------------------- *)

structure ElabCore =
struct
  open Syntax StatObj
  structure IS = IdStatus

  fun R n show body = Trace.rule (fn () => n) show body
  fun cj left phrase show x = left ^ " |- " ^ cut phrase ^ " => " ^ show x
  fun showVEtau (VE, tau) = "(" ^ showVE VE ^ ", " ^ showType tau ^ ")"
  fun showVETE (VE, TE) = showVE VE ^ ", " ^ showTE TE
  fun showRow rho = showType (rowT rho)

  (* type(scon) [Section 4.1] *)
  fun typeSCon (INTscon _) = tauInt
    | typeSCon (STRINGscon _) = tauString

  (* C(longvid), C(longtycon) [Section 4.3] *)
  fun findLongVId (C : Context, longvid) =
      case findLongVIdE (#E C, longvid) of SOME x => x | NONE => raise Error ("unknown identifier " ^ ppLong longvid)
  fun findLongTyCon (C : Context, longtycon) =
      case findLongTyConE (#E C, longtycon) of SOME x => x | NONE => raise Error ("unknown type " ^ ppLong longtycon)
  fun findLongStrId (C : Context, longstrid) =
      case findLongStrIdE (#E C, longstrid) of SOME x => x | NONE => raise Error ("unknown structure " ^ ppLong longstrid)

  (* Non-expansive expressions [Section 4.7] *)
  fun isConLongVId (C : Context) longvid =
      longvid <> ([], "ref") andalso
      (case findLongVIdE (#E C, longvid) of SOME (_, is) => is = IS.c orelse is = IS.e | NONE => false)
  fun isNonExpansiveAtExp C (SCONAtExp _) = true
    | isNonExpansiveAtExp C (IDAtExp _) = true
    | isNonExpansiveAtExp C (RECORDAtExp NONE) = true
    | isNonExpansiveAtExp C (RECORDAtExp (SOME r)) = isNonExpansiveExpRow C r
    | isNonExpansiveAtExp C (PARAtExp e) = isNonExpansiveExp C e
    | isNonExpansiveAtExp C _ = false
  and isNonExpansiveExpRow C (ExpRow (_, e, NONE)) = isNonExpansiveExp C e
    | isNonExpansiveExpRow C (ExpRow (_, e, SOME r)) = isNonExpansiveExp C e andalso isNonExpansiveExpRow C r
  and isNonExpansiveExp C (ATExp a) = isNonExpansiveAtExp C a
    | isNonExpansiveExp C (APPExp (ATExp (IDAtExp longvid), a)) = isConLongVId C longvid andalso isNonExpansiveAtExp C a
    | isNonExpansiveExp C (APPExp (ATExp (PARAtExp (ATExp (IDAtExp longvid))), a)) = isConLongVId C longvid andalso isNonExpansiveAtExp C a
    | isNonExpansiveExp C (FNExp _) = true
    | isNonExpansiveExp C _ = false

  (* Does a pattern bind vid? (for Clos_{C,valbind}) *)
  fun bindsAtPat (IDAtPat ([], vid'), vid) = vid = vid'
    | bindsAtPat (RECORDAtPat (SOME r), vid) = bindsPatRow (r, vid)
    | bindsAtPat (PARAtPat p, vid) = bindsPat (p, vid)
    | bindsAtPat _ = false
  and bindsPatRow (FIELDPatRow (_, p, r), vid) = bindsPat (p, vid) orelse (case r of SOME r => bindsPatRow (r, vid) | NONE => false)
    | bindsPatRow (DOTSPatRow, _) = false
  and bindsPat (ATPat a, vid) = bindsAtPat (a, vid)
    | bindsPat (CONPat (_, a), vid) = bindsAtPat (a, vid)
    | bindsPat (COLONPat (p, _), vid) = bindsPat (p, vid)
    | bindsPat (ASPat (vid', _, p), vid) = vid = vid' orelse bindsPat (p, vid)
  fun hasNonExpansiveRHS C (vid, PLAINValBind (pat, exp, valbind_opt)) =
        if bindsPat (pat, vid) then isNonExpansiveExp C exp
        else (case valbind_opt of SOME vb => hasNonExpansiveRHS C (vid, vb) | NONE => true)
    | hasNonExpansiveRHS C (vid, RECValBind _) = true

  (* Clos_{C,valbind} VE [Section 4.8], with the value restriction: HaMLet's Clos.Clos *)
  fun Clos (C, valbind) VE =
      let val tyvarsCtx = tyvarsC C
          val undetsCtx = List.map #1 (undetE (Eof C))
          fun ClosType vid tau =
              if hasNonExpansiveRHS C (vid, valbind) then
                let val tvs = Set.diff op= (tyvarsType tau, tyvarsCtx)
                    val uds = List.filter (fn (z, _) => not (Set.mem op= (z, undetsCtx))) (undetType tau)
                    val invented =
                        List.foldl (fn ((z, cell), acc) =>
                                      case !cell of
                                        Undet {eq, ...} =>
                                          let val a = inventTyVar (eq, tvs @ acc) in cell := TyVar a; acc @ [a] end
                                      | _ => acc) [] uds
                in (tvs @ invented, tau) end
              else ([], tau)
      in Map.mapi (fn (vid, ((_, tau), is)) => (ClosType vid tau, is)) VE end

  (* TE maximises equality [Section 4.9]: HaMLet's StaticEnv.maximiseEquality *)
  fun respectsEquality ((alphas, tau), VE) =
      let val t = tynameOfType tau in
        not (!(#equality t)) orelse eqTyName (t, tRef) orelse
        Map.all (fn (_, ((_, tau_vid), _)) =>
                   case !(deref tau_vid) of FunType (tau', _) => admitsEqualityFcn (alphas, tau') | _ => true) VE
      end
  fun maximiseEquality TE =
      let fun pass () = Map.all (fn (_, (theta, VE)) =>
                                   respectsEquality (theta, VE) orelse
                                   (#equality (tynameOfType (#2 theta)) := false; false)) TE
      in while not (pass ()) do () end

  (* Atomic Expressions                                                     C |- atexp => tau *)

  fun elabAtExp C (atexp as SCONAtExp scon) =
      (* [Rule 1] *)
      R "1" (cj "C" (ppAtExp atexp) showType) (fn () =>
        typeSCon scon)
    | elabAtExp C (atexp as IDAtExp longvid) =
      (* [Rule 2] *)
      R "2" (cj "C" (ppAtExp atexp) showType) (fn () =>
      let val (sigma, is) = findLongVId (C, longvid)                   (* C(longvid) = (sigma, is) *)
          val tau = instance sigma                                     (* sigma > tau: fresh unification variables *)
      in tau end)
    | elabAtExp C (atexp as RECORDAtExp exprow_opt) =
      (* [Rule 3] *)
      R "3" (cj "C" (ppAtExp atexp) showType) (fn () =>
      let val rho = case exprow_opt of NONE => [] | SOME exprow => elabExpRow C exprow
      in rowT rho end)
    | elabAtExp C (atexp as LETAtExp (dec, exp)) =
      (* [Rule 4] *)
      R "4" (cj "C" (ppAtExp atexp) showType) (fn () =>
      let val E   = elabDec C dec
          val tau = elabExp (oplusE (C, E)) exp
      in check (subsetTN (tynamesType tau, Tof C), "escaping local type name in let expression")   (* tynames tau subset T of C *)
       ; tau end)
    | elabAtExp C (atexp as PARAtExp exp) =
      (* [Rule 5] *)
      R "5" (cj "C" (ppAtExp atexp) showType) (fn () =>
        elabExp C exp)

  (* Expression Rows                                                        C |- exprow => rho *)

  and elabExpRow C (exprow as ExpRow (lab, exp, exprow_opt)) =
      (* [Rule 6] *)
      R "6" (cj "C" (ppExpRow exprow) showRow) (fn () =>
      let val tau = elabExp C exp
          val rho = case exprow_opt of NONE => [] | SOME exprow' => elabExpRow C exprow'
      in insertRow (rho, lab, tau) end)

  (* Expressions                                                            C |- exp => tau *)

  and elabExp C (exp as ATExp atexp) =
      (* [Rule 7] *)
      R "7" (cj "C" (ppExp exp) showType) (fn () =>
        elabAtExp C atexp)
    | elabExp C (exp0 as APPExp (exp, atexp)) =
      (* [Rule 8] *)
      R "8" (cj "C" (ppExp exp0) showType) (fn () =>
      let val tau_exp = elabExp C exp
          val tau'    = elabAtExp C atexp
          val tau     = guess false
      in unifyOr "type mismatch on application" (tau_exp, fnT (tau', tau))   (* the premise's tau' -> tau *)
       ; tau end)
    | elabExp C (exp0 as HANDLEExp (exp, match)) =
      (* [Rule 10] *)
      R "10" (cj "C" (ppExp exp0) showType) (fn () =>
      let val tau       = elabExp C exp
          val tau_match = elabMatch C match
      in unifyOr "type mismatch in handler" (fnT (tauExn, tau), tau_match)
       ; tau end)
    | elabExp C (exp0 as RAISEExp exp) =
      (* [Rule 11] *)
      R "11" (cj "C" (ppExp exp0) showType) (fn () =>
      let val tau_exp = elabExp C exp
          val tau     = guess false                                    (* tau does not occur in the premise *)
      in unifyOr "raised expression is not an exception" (tau_exp, tauExn)
       ; tau end)
    | elabExp C (exp0 as FNExp match) =
      (* [Rule 12] *)
      R "12" (cj "C" (ppExp exp0) showType) (fn () =>
        elabMatch C match)

  (* Matches                                                                C |- match => tau *)

  and elabMatch C (match0 as Match (mrule, match_opt)) =
      (* [Rule 13] *)
      R "13" (cj "C" (ppMatch match0) showType) (fn () =>
      let val tau = elabMrule C mrule
      in (case match_opt of
            NONE => ()
          | SOME match => unifyOr "type mismatch between match rules" (tau, elabMatch C match))
       ; tau end)

  (* Match Rules                                                            C |- mrule => tau *)

  and elabMrule C (mrule as Mrule (pat, exp)) =
      (* [Rule 14] *)
      R "14" (cj "C" (ppMrule mrule) showType) (fn () =>
      let val (VE, tau) = elabPat C pat
          val tau'      = elabExp (plusVE (C, VE)) exp
      in check (subsetTN (tynamesVE VE, Tof C), "inconsistent type names")   (* tynames VE subset T of C *)
       ; fnT (tau, tau') end)

  (* Declarations                                                           C |- dec => E *)

  (*@rule 15
    U = tyvars(tyvarseq)
    C + U |- valbind => VE      VE' = Clos_{C,valbind} VE      U inter tyvars VE' = {}
    ---
    C |- val tyvarseq valbind => VE' in Env
  @*)
  and elabDec C (dec as VALDec (tyvarseq, valbind)) =
      (* [Rule 15] *)
      R "15" (cj "C" (ppDec dec) showEnvE) (fn () =>
      let val U   = tyvarseq                                           (* U = tyvars(tyvarseq); 4.6's implicit scoping omitted *)
          val VE  = elabValBind (plusU (C, U)) valbind
          val VE' = Clos (C, valbind) VE                               (* the closure point: after valbind is solved *)
      in check (Set.disjoint op= (U, tyvarsVE VE'), "explicit type variables cannot be generalised")   (* U inter tyvars VE' = {} *)
       ; fromVE VE' end)
    | elabDec C (dec as DATATYPEDec datbind) =
      (* [Rule 17] *)
      R "17" (cj "C" (ppDec dec) showEnvE) (fn () =>
      let val TE_rec   = recDatBind C datbind                          (* [Rule 28, part 1]: the TE of C (+) TE, before it exists *)
          val (VE, TE) = elabDatBind (oplusTE (C, TE_rec)) datbind
      in maximiseEquality TE                                           (* TE maximises equality *)
       ; check (Map.all (fn (_, (theta, _)) => not (memTN (tynameOfType (#2 theta), Tof C))) TE,   (* forall (t, VE') in Ran TE, t notin T of C *)
                "inconsistent type names")
       ; fromVEandTE (VE, TE) end)
    | elabDec C (dec as EXCEPTIONDec exbind) =
      (* [Rule 20] *)
      R "20" (cj "C" (ppDec dec) showEnvE) (fn () =>
        fromVE (elabExBind C exbind))
    | elabDec C EMPTYDec =
      (* [Rule 23] *)
      R "23" (cj "C" "" showEnvE) (fn () =>
        emptyE)
    | elabDec C (dec as SEQDec (dec1, dec2)) =
      (* [Rule 24] *)
      R "24" (cj "C" (ppDec dec) showEnvE) (fn () =>
      let val E1 = elabDec C dec1
          val E2 = elabDec (oplusE (C, E1)) dec2
      in plusE (E1, E2) end)

  (* Value Bindings                                                         C |- valbind => VE *)

  and elabValBind C (valbind as PLAINValBind (pat, exp, valbind_opt)) =
      (* [Rule 25] *)
      R "25" (cj "C" (ppValBind valbind) showVE) (fn () =>
      let val (VE, tau) = elabPat C pat
          val tau_exp   = elabExp C exp
          val _         = unifyOr "type mismatch between pattern and expression" (tau, tau_exp)   (* the rule's one tau *)
          val VE'       = case valbind_opt of NONE => Map.empty | SOME valbind' => elabValBind C valbind'
      in Map.plus (VE, VE') end)
    | elabValBind C (valbind0 as RECValBind valbind) =
      (* [Rule 26] *)
      R "26" (cj "C" (ppValBind valbind0) showVE) (fn () =>
      let val VE_rec = recValBind C valbind                            (* the VE of C + VE, guessed before it exists *)
          val VE     = elabValBind (plusVE (C, VE_rec)) valbind
      in Map.app (fn (vid, ((_, tau), _)) =>                           (* the premise's VE is the conclusion's VE: unify *)
                    case Map.find (VE_rec, vid) of
                      SOME ((_, tau_rec), _) => unifyOr "type mismatch in recursive binding" (tau, tau_rec)
                    | NONE => ()) VE
       ; check (subsetTN (tynamesVE VE, Tof C), "invalid introduction of type names")   (* tynames VE subset T of C *)
       ; VE end)

  (* Datatype Bindings                                                      C |- datbind => VE, TE *)

  and elabDatBind C (datbind as DatBind (tyvarseq, tycon, conbind, datbind_opt)) =
      (* [Rule 28, part 2] *)
      R "28" (cj "C" (ppDatBind datbind) showVETE) (fn () =>
      let val ((alphas, tau), _) = valOf (Map.find (TEof (Eof C), tycon))   (* tycon was put into C by part 1 *)
          val t          = tynameOfType tau
          val VE         = elabConBind (C, tau) conbind
          val (VE', TE') = case datbind_opt of NONE => (Map.empty, Map.empty) | SOME datbind' => elabDatBind C datbind'
          val ClosVE     = ClosVE VE
      in check (#arity t = List.length alphas, "inconsistent arity")  (* arity t = k *)
       ; check (Map.all (fn (_, (theta', _)) => not (eqTyName (t, tynameOfType (#2 theta')))) TE', "inconsistent type names")   (* forall (t', VE'') in Ran TE', t <> t' *)
       ; (Map.plus (ClosVE, VE'), Map.insert (TE', tycon, ((alphas, tau), ClosVE))) end)

  (* Constructor Bindings                                                   C, tau |- conbind => VE *)

  and elabConBind (C, tau) (conbind as ConBind (vid, ty_opt, conbind_opt)) =
      (* [Rule 29] *)
      R "29" (cj "C, tau" (ppConBind conbind) showVE) (fn () =>
      let val tau_vid = case ty_opt of NONE => tau | SOME ty => fnT (elabTy C ty, tau)   (* <C |- ty => tau'> *)
          val VE      = case conbind_opt of NONE => Map.empty | SOME conbind' => elabConBind (C, tau) conbind'
      in Map.insert (VE, vid, (([], tau_vid), IS.c)) end)

  (* Exception Bindings                                                     C |- exbind => VE *)

  and elabExBind C (exbind as ExBind (vid, ty_opt, exbind_opt)) =
      (* [Rule 30] *)
      R "30" (cj "C" (ppExBind exbind) showVE) (fn () =>
      let val tau_vid = case ty_opt of NONE => tauExn | SOME ty => fnT (elabTy C ty, tauExn)
          val VE      = case exbind_opt of NONE => Map.empty | SOME exbind' => elabExBind C exbind'
      in Map.insert (VE, vid, (([], tau_vid), IS.e)) end)

  (* Atomic Patterns                                                        C |- atpat => (VE, tau) *)

  and elabAtPat C WILDCARDAtPat =
      (* [Rule 32] *)
      R "32" (cj "C" "_" showVEtau) (fn () =>
        (Map.empty, guess false))
    | elabAtPat C (atpat as SCONAtPat scon) =
      (* [Rule 33] *)
      R "33" (cj "C" (ppAtPat atpat) showVEtau) (fn () =>
        (Map.empty, typeSCon scon))
    | elabAtPat C (atpat as IDAtPat (longvid as (strids, vid))) =
      (* [Rules 34 and 35] -- "the context C determines which of rules 34 and 35 applies" *)
      let val which = ref "34" in
      Trace.rule (fn () => !which) (cj "C" (ppAtPat atpat) showVEtau) (fn () =>
        if null strids andalso (case findVId (C, vid) of NONE => true | SOME (_, is) => is = IS.v) then
          (* [Rule 34]  vid notin Dom(C) or is of C(vid) = v *)
          let val tau = guess false
          in (Map.singleton (vid, (([], tau), IS.v)), tau) end
        else
          (* [Rule 35]  C(longvid) = (sigma, is), is <> v, sigma > tau^(k) t *)
          let val _ = which := "35"
              val (sigma, is) = findLongVId (C, longvid)
              val _   = check (is <> IS.v, "non-constructor in pattern: " ^ ppLong longvid)
              val tau = instance sigma
          in case !(deref tau) of
               ConsType _ => (Map.empty, tau)
             | _ => raise Error ("constructor needs an argument in pattern: " ^ ppLong longvid)
          end)
      end
    | elabAtPat C (atpat as RECORDAtPat patrow_opt) =
      (* [Rule 36] outside N: record patterns, for the tuple derived form *)
      R "36" (cj "C" (ppAtPat atpat) showVEtau) (fn () =>
      let val (VE, rho) = case patrow_opt of NONE => (Map.empty, []) | SOME patrow => elabPatRow C patrow
      in (VE, rowT rho) end)
    | elabAtPat C (atpat as PARAtPat pat) =
      (* [Rule 37] *)
      R "37" (cj "C" (ppAtPat atpat) showVEtau) (fn () =>
        elabPat C pat)

  (* Pattern Rows                                                           C |- patrow => (VE, rho) *)

  and elabPatRow C DOTSPatRow =
      (* [Rule 38] outside N: flexible records are not implemented *)
        raise Error "flexible record patterns are outside N"
    | elabPatRow C (patrow as FIELDPatRow (lab, pat, patrow_opt)) =
      (* [Rule 39] outside N *)
      R "39" (cj "C" (ppPatRow patrow) (fn (VE, rho) => "(" ^ showVE VE ^ ", " ^ showRow rho ^ ")")) (fn () =>
      let val (VE, tau)  = elabPat C pat
          val (VE', rho) = case patrow_opt of NONE => (Map.empty, []) | SOME patrow' => elabPatRow C patrow'
      in check (Map.disjointDom (VE, VE'), "duplicate variable in pattern")
       ; (Map.plus (VE, VE'), insertRow (rho, lab, tau)) end)

  (* Patterns                                                               C |- pat => (VE, tau) *)

  and elabPat C (pat as ATPat atpat) =
      (* [Rule 40] *)
      R "40" (cj "C" (ppPat pat) showVEtau) (fn () =>
        elabAtPat C atpat)
    | elabPat C (pat as CONPat (longvid, atpat)) =
      (* [Rule 41] *)
      R "41" (cj "C" (ppPat pat) showVEtau) (fn () =>
      let val (sigma, is) = findLongVId (C, longvid)                   (* C(longvid) = (sigma, is) *)
          val _ = check (is <> IS.v, "non-constructor in pattern: " ^ ppLong longvid)   (* is <> v *)
          val (tau', tau) = case !(deref (instance sigma)) of          (* sigma > tau' -> tau *)
                              FunType (tau', tau) => (tau', tau)
                            | _ => raise Error ("misplaced nullary constructor " ^ ppLong longvid)
          val (VE, tau_atpat) = elabAtPat C atpat
      in unifyOr "type mismatch in constructor pattern" (tau', tau_atpat)
       ; (VE, tau) end)
    | elabPat C (pat0 as COLONPat (pat, ty)) =
      (* [Rule 42] *)
      R "42" (cj "C" (ppPat pat0) showVEtau) (fn () =>
      let val (VE, tau) = elabPat C pat
          val tau_ty    = elabTy C ty
      in unifyOr "pattern does not match annotation" (tau, tau_ty)
       ; (VE, tau) end)
    | elabPat C (pat0 as ASPat (vid, ty_opt, pat)) =
      (* [Rule 43] *)
      R "43" (cj "C" (ppPat pat0) showVEtau) (fn () =>
      let val _ = check (case findVId (C, vid) of NONE => true | SOME (_, is) => is = IS.v,   (* vid notin Dom(C) or is of C(vid) = v *)
                         "misplaced constructor in layered pattern")
          val (VE, tau) = elabPat C pat
          val _ = case ty_opt of NONE => () | SOME ty => unifyOr "pattern does not match annotation" (tau, elabTy C ty)
      in check (not (Map.inDomain (VE, vid)), "duplicate variable in pattern")   (* vid notin Dom VE *)
       ; (Map.insert (VE, vid, (([], tau), IS.v)), tau) end)

  (* Type Expressions                                                       C |- ty => tau *)

  and elabTy C (ty as VARTy alpha) =
      (* [Rule 44] *)
      R "44" (cj "C" (ppTy ty) showType) (fn () =>
        tyvar alpha)
    | elabTy C (ty as CONTy (tys, longtycon)) =
      (* [Rule 46] *)
      R "46" (cj "C" (ppTy ty) showType) (fn () =>
      let val taus        = List.map (elabTy C) tys
          val (theta, VE) = findLongTyCon (C, longtycon)               (* C(longtycon) = (theta, VE) *)
      in applyTypeFcn (taus, theta) end)
    | elabTy C (ty0 as ARROWTy (ty, ty')) =
      (* [Rule 47] *)
      R "47" (cj "C" (ppTy ty0) showType) (fn () =>
      let val tau  = elabTy C ty
          val tau' = elabTy C ty'
      in fnT (tau, tau') end)
    | elabTy C (ty0 as PARTy ty) =
      (* [Rule 48] outside N *)
      R "48" (cj "C" (ppTy ty0) showType) (fn () =>
        elabTy C ty)

  (* The guessed VE for rule 26's C + VE (HaMLet's recValBind): one unification variable per bound vid *)
  and recValBind C (PLAINValBind (pat, _, valbind_opt)) =
        Map.plus (recPat C pat, case valbind_opt of NONE => Map.empty | SOME vb => recValBind C vb)
    | recValBind C (RECValBind valbind) = recValBind C valbind
  and recPat C (ATPat atpat) = recAtPat C atpat
    | recPat C (CONPat (_, atpat)) = recAtPat C atpat
    | recPat C (COLONPat (pat, _)) = recPat C pat
    | recPat C (ASPat (vid, _, pat)) = Map.insert (recPat C pat, vid, (([], guess false), IS.v))
  and recAtPat C (IDAtPat ([], vid)) = Map.singleton (vid, (([], guess false), IS.v))
    | recAtPat C (RECORDAtPat (SOME patrow)) = recPatRow C patrow
    | recAtPat C (PARAtPat pat) = recPat C pat
    | recAtPat C _ = Map.empty
  and recPatRow C (FIELDPatRow (_, pat, patrow_opt)) =
        Map.plus (recPat C pat, case patrow_opt of NONE => Map.empty | SOME pr => recPatRow C pr)
    | recPatRow C DOTSPatRow = Map.empty

  (* The TE for rule 17's C (+) TE (HaMLet's recDatBind): rule 28's t, chosen fresh *)
  and recDatBind C (DatBind (alphas, tycon, conbind, datbind_opt)) =
      (* [Rule 28, part 1]  tyvarseq = alpha^(k), t notin T of C (a fresh stamp), arity t = k *)
      let val t   = freshTyName (tycon, List.length alphas, true)      (* equality: maximised by rule 17 *)
          val tau = consType (List.map tyvar alphas, t)
          val TE' = case datbind_opt of NONE => Map.empty | SOME datbind' => recDatBind C datbind'
      in Map.insert (TE', tycon, ((alphas, tau), Map.empty)) end
end

(* --------------------------------------------------------------------- *)
(* 5.14  Inference rules of the static semantics for Modules (the slice)    *)
(* --------------------------------------------------------------------- *)

structure ElabModule =
struct
  open Syntax StatObj
  structure IS = IdStatus
  val R = ElabCore.R
  val cj = ElabCore.cj
  fun showSig (T, E) = "(" ^ showT T ^ ")" ^ showEnvE E
  fun showFunSig (T, (E, Sigma)) = "(" ^ showT T ^ ")(" ^ showEnvE E ^ ", " ^ showSig Sigma ^ ")"
  fun showF F = "{" ^ String.concatWith ", " (List.map (fn (f, Phi) => f ^ " |-> " ^ showFunSig Phi) (Map.entries F)) ^ "}"
  fun showSE SE = showEnvE (fromSE SE)

  fun findFunId (B : Basis, funid) =
      case Map.find (#F B, funid) of SOME Phi => Phi | NONE => raise Error ("unknown functor " ^ funid)
  fun findLongStrId (B : Basis, longstrid) =
      case findLongStrIdE (#E B, longstrid) of SOME E => E | NONE => raise Error ("unknown structure " ^ ppLong longstrid)

  (* Structure Expressions                                                  B |- strexp => E *)

  (*@rule 54
    B |- strexp => E      B(funid) >= (E'', (T')E'), E > E''
    (tynames E union T of B) inter T' = {}
    ---
    B |- funid ( strexp ) => E'
  @*)
  fun elabStrExp B (strexp as STRUCTStrExp strdec) =
      (* [Rule 50] *)
      R "50" (cj "B" (ppStrExp strexp) showEnvE) (fn () =>
        elabStrDec B strdec)
    | elabStrExp B (strexp as IDStrExp longstrid) =
      (* [Rule 51] outside N *)
      R "51" (cj "B" (ppStrExp strexp) showEnvE) (fn () =>
        findLongStrId (B, longstrid))
    | elabStrExp B (strexp0 as COLONStrExp (strexp, sigexp)) =
      (* [Rule 52] *)
      R "52" (cj "B" (ppStrExp strexp0) showEnvE) (fn () =>
      let val E        = elabStrExp B strexp
          val Sigma    = elabSigExp B sigexp
          val (E', phi) = sigMatch (E, Sigma)                          (* Sigma >= E' < E: realisation, then enrichment *)
                          handle SigMatch => raise Error "structure does not match annotation"
      in E' end)
    | elabStrExp B (strexp0 as APPStrExp (funid, strexp)) =
      (* [Rule 54] *)
      R "54" (cj "B" (ppStrExp strexp0) showEnvE) (fn () =>
      let val E = elabStrExp B strexp
          val (T_f, (E_f, (T_f', E_f'))) = findFunId (B, funid)        (* B(funid) = (T)(E, (T')E') *)
          val (E'', phi) = sigMatch (E, (T_f, E_f))                    (* B(funid) >= (E'', ...), E > E'': the realisation phi *)
                           handle SigMatch => raise Error "signature mismatch in functor application"
          val (T', E') = sigRename (T_f', realiseE phi E_f')           (* (T')E' with T' renamed apart *)
      in check (disjointTN (unionTN (tynamesE E, #T B), T'), "inconsistent type names")   (* (tynames E union T of B) inter T' = {} *)
       ; Trace.emit (!Trace.depth) ("phi = " ^ showRealisation phi)
       ; E' end)

  (* Structure-level Declarations                                           B |- strdec => E   (outside N) *)

  and elabStrDec B (strdec as DECStrDec dec) =
      (* [Rule 56] outside N *)
      R "56" (cj "B" (ppStrDec strdec) showEnvE) (fn () =>
        ElabCore.elabDec (Cof B) dec)
    | elabStrDec B (strdec as STRUCTUREStrDec strbind) =
      (* [Rule 57] outside N *)
      R "57" (cj "B" (ppStrDec strdec) showEnvE) (fn () =>
        fromSE (elabStrBind B strbind))
    | elabStrDec B EMPTYStrDec =
      (* [Rule 59] outside N *)
      R "59" (cj "B" "" showEnvE) (fn () =>
        emptyE)
    | elabStrDec B (strdec as SEQStrDec (strdec1, strdec2)) =
      (* [Rule 60] outside N *)
      R "60" (cj "B" (ppStrDec strdec) showEnvE) (fn () =>
      let val E1 = elabStrDec B strdec1
          val E2 = elabStrDec (oplusEB (B, E1)) strdec2
      in plusE (E1, E2) end)

  (* Structure Bindings                                                     B |- strbind => SE   (outside N) *)

  and elabStrBind B (strbind as StrBind (strid, strexp, strbind_opt)) =
      (* [Rule 61] outside N *)
      R "61" (cj "B" (ppStrBind strbind) showSE) (fn () =>
      let val E  = elabStrExp B strexp
          val SE = case strbind_opt of NONE => Map.empty | SOME strbind' => elabStrBind (plusTB (B, tynamesE E)) strbind'
      in Map.insert (SE, strid, E) end)

  (* Signature Expressions                                                  B |- sigexp => E ; B |- sigexp => Sigma   (outside N) *)

  and elabSigExpE B (sigexp as SIGSigExp spec) =
      (* [Rule 62] outside N *)
      R "62" (cj "B" (ppSigExp sigexp) showEnvE) (fn () =>
        elabSpec B spec)
  and elabSigExp B sigexp =
      (* [Rule 65] outside N: B |- sigexp => E, T = tynames E \ (T of B) *)
      R "65" (cj "B" (ppSigExp sigexp) showSig) (fn () =>
      let val E = elabSigExpE B sigexp
          val T = diffTN (tynamesE E, #T B)
      in (T, E) end)

  (* Specifications                                                         B |- spec => E   (outside N) *)

  and elabSpec B (spec as VALSpec (vid, ty)) =
      (* [Rules 68 and 79] outside N: C of B |- ty => tau; {vid |-> (Clos tau, v)} *)
      R "68" (cj "B" (ppSpec spec) showEnvE) (fn () =>
      let val tau = ElabCore.elabTy (Cof B) ty
      in fromVE (Map.singleton (vid, (ClosScheme tau, IS.v))) end)
    | elabSpec B (spec as TYPESpec (alphas, tycon)) =
      (* [Rules 69 and 80] outside N: t notin T of C, arity t = k, t does not admit equality *)
      R "69" (cj "B" (ppSpec spec) showEnvE) (fn () =>
      let val t = freshTyName (tycon, List.length alphas, false)
      in fromTE (Map.singleton (tycon, ((alphas, consType (List.map tyvar alphas, t)), Map.empty))) end)
    | elabSpec B (spec as EQTYPESpec (alphas, tycon)) =
      (* [Rules 70 and 80] outside N *)
      R "70" (cj "B" (ppSpec spec) showEnvE) (fn () =>
      let val t = freshTyName (tycon, List.length alphas, true)
      in fromTE (Map.singleton (tycon, ((alphas, consType (List.map tyvar alphas, t)), Map.empty))) end)
    | elabSpec B EMPTYSpec =
      (* [Rule 76] outside N *)
      R "76" (cj "B" "" showEnvE) (fn () =>
        emptyE)
    | elabSpec B (spec as SEQSpec (spec1, spec2)) =
      (* [Rule 77] outside N *)
      R "77" (cj "B" (ppSpec spec) showEnvE) (fn () =>
      let val E1 = elabSpec B spec1
          val E2 = elabSpec (oplusEB (B, E1)) spec2
      in plusE (E1, E2) end)

  (* Functor Bindings                                                       B |- funbind => F *)

  and elabFunBind B (funbind as FunBind (funid, strid, sigexp, strexp, funbind_opt)) =
      (* [Rule 86] *)
      R "86" (cj "B" (ppFunBind funbind) showF) (fn () =>
      let val (T, E) = elabSigExp B sigexp
          val E'     = elabStrExp (oplusSEB (B, Map.singleton (strid, E))) strexp
          val _      = check (disjointTN (T, #T B), "inconsistent type names")   (* T inter (T of B) = {} *)
          val T'     = diffTN (tynamesE E', unionTN (#T B, T))         (* T' = tynames E' \ ((T of B) union T) *)
          val F      = case funbind_opt of NONE => Map.empty | SOME funbind' => elabFunBind B funbind'
      in Map.insert (F, funid, (T, (E, (T', E')))) end)
end

(* --------------------------------------------------------------------- *)
(* 6.7  Inference rules of the dynamic semantics for the Core                *)
(*      Every function takes the state s and returns (result, s'): the     *)
(*      state convention written out. Packets propagate as the SML         *)
(*      exception Pack: the exception convention written out by SML.       *)
(* --------------------------------------------------------------------- *)

structure EvalCore =
struct
  open Syntax DynObj
  structure IS = IdStatus

  fun R n show body = Trace.rule (fn () => n) show body
  fun cj left phrase show (x, s') = "s, " ^ left ^ " |- " ^ cut phrase ^ " => " ^ show x ^ ", " ^ showState s'
  fun showF show (RES x) = show x
    | showF show FAIL = "FAIL"
  fun mapRES f (RES x, s) = (RES (f x), s)
    | mapRES f (FAIL, s) = (FAIL, s)

  val enMatch : ExName = {stamp = 1, name = "Match"}
  val enBind  : ExName = {stamp = 2, name = "Bind"}

  (* val(scon) [Section 6.2] *)
  fun valSCon (INTscon n) = SVal (INT n)
    | valSCon (STRINGscon s) = SVal (STRING s)

  fun findLongVId (E, longvid) =
      case findLongVIdE (E, longvid) of SOME x => x | NONE => raise Error ("runtime error: unknown identifier " ^ ppLong longvid)

  (* Atomic Expressions                                                     s, E |- atexp => v, s' *)

  fun evalAtExp s E (atexp as SCONAtExp scon) =
      (* [Rule 90] *)
      R "90" (cj "E" (ppAtExp atexp) showVal) (fn () =>
        (valSCon scon, s))
    | evalAtExp s E (atexp as IDAtExp longvid) =
      (* [Rule 91] *)
      R "91" (cj "E" (ppAtExp atexp) showVal) (fn () =>
      let val (v, is) = findLongVId (E, longvid)                        (* E(longvid) = (v, is) *)
      in (v, s) end)
    | evalAtExp s E (atexp as RECORDAtExp exprow_opt) =
      (* [Rule 92] outside N's list (the tuple derived form needs it) *)
      R "92" (cj "E" (ppAtExp atexp) showVal) (fn () =>
      let val (r, s1) = case exprow_opt of NONE => ([], s) | SOME exprow => evalExpRow s E exprow
      in (Record r, s1) end)
    | evalAtExp s E (atexp as LETAtExp (dec, exp)) =
      (* [Rule 93] *)
      R "93" (cj "E" (ppAtExp atexp) showVal) (fn () =>
      let val (E', s1) = evalDec s E dec
          val (v, s2)  = evalExp s1 (plusE (E, E')) exp
      in (v, s2) end)
    | evalAtExp s E (atexp as PARAtExp exp) =
      (* [Rule 94] *)
      R "94" (cj "E" (ppAtExp atexp) showVal) (fn () =>
        evalExp s E exp)

  (* Expression Rows                                                        s, E |- exprow => r, s' *)

  and evalExpRow s E (exprow as ExpRow (lab, exp, exprow_opt)) =
      (* [Rule 95] outside N's list *)
      R "95" (cj "E" (ppExpRow exprow) (fn r => showVal (Record r))) (fn () =>
      let val (v, s1) = evalExp s E exp
          val (r, s2) = case exprow_opt of NONE => ([], s1) | SOME exprow' => evalExpRow s1 E exprow'
      in (StatObj.insertRow (r, lab, v), s2) end)

  (* Expressions                                                            s, E |- exp => v, s' *)

  and evalExp s E (exp as ATExp atexp) =
      (* [Rule 96] *)
      R "96" (cj "E" (ppExp exp) showVal) (fn () =>
        evalAtExp s E atexp)
    | evalExp s E (exp0 as APPExp (exp, atexp)) =
      (* [Rules 97 to 103] -- one phrase, seven rules: the first premise E |- exp => f decides;
         the state threads s -> s1 -> s2 -> s3 through the premises, left to right *)
      let val which = ref "97" in
      Trace.rule (fn () => !which) (cj "E" (ppExp exp0) showVal) (fn () =>
      let val (f, s1) = evalExp s E exp
      in case f of
           VId vid =>
             if vid <> "ref" then
               (* [Rule 97]  vid <> ref *)
               let val (v, s2) = evalAtExp s1 E atexp
               in (VIdVal (vid, v), s2) end
             else
               (* [Rule 99]  s, E |- exp => ref, s'   s', E |- atexp => v, s''   a notin Dom(mem of s'') *)
               let val _       = which := "99"
                   val (v, s2) = evalAtExp s1 E atexp
                   val a       = freshAddr s2
               in (Addr a, insertAddr (s2, a, v)) end                  (* a, s'' + {a |-> v} *)
         | ExVal (ExName en) =>
             (* [Rule 98] *)
             let val _       = which := "98"
                 val (v, s2) = evalAtExp s1 E atexp
             in (ExVal (ExNameVal (en, v)), s2) end
         | Assign =>
             (* [Rule 100]  s, E |- exp => :=, s'   s', E |- atexp => {1 |-> a, 2 |-> v}, s'' *)
             let val _       = which := "100"
                 val (r, s2) = evalAtExp s1 E atexp
                 val (a, v)  = case r of
                                 Record [("1", Addr a), ("2", v)] => (a, v)
                               | _ => raise Error "runtime type error: := expects {1 |-> a, 2 |-> v}"
             in (Record [], insertAddr (s2, a, v)) end                 (* {} in Val, s'' + {a |-> v} *)
         | BasVal b =>
             (* [Rule 101]  APPLY(b, v) = v'/p *)
             let val _       = which := "101"
                 val (v, s2) = evalAtExp s1 E atexp
                 val v'      = APPLY s2 (b, v)
             in (v', s2) end
         | FcnClosure (match, E', VE) =>
             let val _       = which := "102"
                 val (v, s2) = evalAtExp s1 E atexp
             in case evalMatch s2 (plusVE (E', Rec VE), v) match of     (* E' + Rec VE, v |- match => v'/FAIL *)
                  (RES v', s3) =>
                    (* [Rule 102] *)
                    (v', s3)
                | (FAIL, s3) =>
                    (* [Rule 103]  => [Match] *)
                    ( which := "103"
                    ; Trace.raiseAs "103" (cj "E" (ppExp exp0) showPack (ExName enMatch, s3)) (Pack (ExName enMatch, s3)) )
             end
         | _ => raise Error ("runtime type error: not applicable: " ^ showVal f)
      end)
      end
    | evalExp s E (exp0 as HANDLEExp (exp, match)) =
      (* [Rule 104] -- the only rule exempt from the exception convention: the `handle` below is the exemption *)
      let val which = ref "104" in
      Trace.rule (fn () => !which) (cj "E" (ppExp exp0) showVal) (fn () =>
        (evalExp s E exp)
        handle Pack (e, s1) =>
          (case evalMatch s1 (E, ExVal e) match of                     (* E, e |- match => v/FAIL *)
             (RES v, s2) =>
               (* [Rule 105] *)
               (which := "105"; (v, s2))
           | (FAIL, s2) =>
               (* [Rule 106]  => [e] *)
               ( which := "106"
               ; Trace.raiseAs "106" (cj "E" (ppExp exp0) showPack (e, s2)) (Pack (e, s2)) )))
      end
    | evalExp s E (exp0 as RAISEExp exp) =
      (* [Rule 107]  E |- exp => e  /  E |- raise exp => [e] *)
      R "107" (cj "E" (ppExp exp0) showVal) (fn () =>
      let val (v, s1) = evalExp s E exp
          val e       = case v of ExVal e => e | _ => raise Error "runtime type error: exception value expected"
      in Trace.raiseAs "107" (cj "E" (ppExp exp0) showPack (e, s1)) (Pack (e, s1)) end)
    | evalExp s E (exp0 as FNExp match) =
      (* [Rule 108] *)
      R "108" (cj "E" (ppExp exp0) showVal) (fn () =>
        (FcnClosure (match, E, Map.empty), s))

  (* Matches                                                                s, E, v |- match => v'/FAIL, s' *)

  and evalMatch s (E, v) (match0 as Match (mrule, match_opt)) =
      let val which = ref "109" in
      Trace.rule (fn () => !which) (cj ("E, " ^ showVal v) (ppMatch match0) (showF showVal)) (fn () =>
        case evalMrule s (E, v) mrule of
          (RES v', s1) =>
            (* [Rule 109] *)
            (RES v', s1)
        | (FAIL, s1) =>
            (case match_opt of
               NONE =>
                 (* [Rule 110] *)
                 (which := "110"; (FAIL, s1))
             | SOME match =>
                 (* [Rule 111] *)
                 (which := "111"; evalMatch s1 (E, v) match)))
      end

  (* Match Rules                                                            s, E, v |- mrule => v'/FAIL, s' *)

  and evalMrule s (E, v) (mrule as Mrule (pat, exp)) =
      let val which = ref "112" in
      Trace.rule (fn () => !which) (cj ("E, " ^ showVal v) (ppMrule mrule) (showF showVal)) (fn () =>
        case evalPat s (E, v) pat of
          (RES VE, s1) =>
            (* [Rule 112] *)
            let val (v', s2) = evalExp s1 (plusVE (E, VE)) exp
            in (RES v', s2) end
        | (FAIL, s1) =>
            (* [Rule 113] *)
            (which := "113"; (FAIL, s1)))
      end

  (* Declarations                                                           s, E |- dec => E', s' *)

  and evalDec s E (dec as VALDec (tyvarseq, valbind)) =
      (* [Rule 114] *)
      R "114" (cj "E" (ppDec dec) showEnvE) (fn () =>
      let val (VE, s1) = evalValBind s E valbind
      in (fromVE VE, s1) end)
    | evalDec s E (dec as DATATYPEDec datbind) =
      (* [Rule 116] *)
      R "116" (cj "E" (ppDec dec) showEnvE) (fn () =>
      let val (VE, TE) = evalDatBind datbind
      in (fromVEandTE (VE, TE), s) end)
    | evalDec s E (dec as EXCEPTIONDec exbind) =
      (* [Rule 119] *)
      R "119" (cj "E" (ppDec dec) showEnvE) (fn () =>
      let val (VE, s1) = evalExBind s E exbind
      in (fromVE VE, s1) end)
    | evalDec s E EMPTYDec =
      (* [Rule 122] *)
      R "122" (cj "E" "" showEnvE) (fn () =>
        (emptyE, s))
    | evalDec s E (dec as SEQDec (dec1, dec2)) =
      (* [Rule 123] *)
      R "123" (cj "E" (ppDec dec) showEnvE) (fn () =>
      let val (E1, s1) = evalDec s E dec1
          val (E2, s2) = evalDec s1 (plusE (E, E1)) dec2
      in (plusE (E1, E2), s2) end)

  (* Value Bindings                                                         s, E |- valbind => VE, s' *)

  and evalValBind s E (valbind as PLAINValBind (pat, exp, valbind_opt)) =
      let val which = ref "124" in
      Trace.rule (fn () => !which) (cj "E" (ppValBind valbind) showVE) (fn () =>
      let val (v, s1) = evalExp s E exp
      in case evalPat s1 (E, v) pat of
           (RES VE, s2) =>
             (* [Rule 124] *)
             let val (VE', s3) = case valbind_opt of NONE => (Map.empty, s2) | SOME valbind' => evalValBind s2 E valbind'
             in (Map.plus (VE, VE'), s3) end
         | (FAIL, s2) =>
             (* [Rule 125]  => [Bind] *)
             ( which := "125"
             ; Trace.raiseAs "125" (cj "E" (ppValBind valbind) showPack (ExName enBind, s2)) (Pack (ExName enBind, s2)) )
      end)
      end
    | evalValBind s E (valbind0 as RECValBind valbind) =
      (* [Rule 126] *)
      R "126" (cj "E" (ppValBind valbind0) showVE) (fn () =>
      let val (VE, s1) = evalValBind s E valbind
      in (Rec VE, s1) end)

  (* Datatype Bindings                                                      |- datbind => VE, TE   (no state, no E) *)

  and evalDatBind (datbind as DatBind (tyvarseq, tycon, conbind, datbind_opt)) =
      (* [Rule 128] *)
      Trace.rule (fn () => "128") (fn (VE, TE) => "|- " ^ cut (ppDatBind datbind) ^ " => " ^ showVE VE ^ ", TE") (fn () =>
      let val VE         = evalConBind conbind
          val (VE', TE') = case datbind_opt of NONE => (Map.empty, Map.empty) | SOME datbind' => evalDatBind datbind'
      in (Map.plus (VE, VE'), Map.insert (TE', tycon, VE)) end)

  (* Constructor Bindings                                                   |- conbind => VE *)

  and evalConBind (conbind as ConBind (vid, _, conbind_opt)) =
      (* [Rule 129] *)
      Trace.rule (fn () => "129") (fn VE => "|- " ^ cut (ppConBind conbind) ^ " => " ^ showVE VE) (fn () =>
      let val VE = case conbind_opt of NONE => Map.empty | SOME conbind' => evalConBind conbind'
      in Map.insert (VE, vid, (VId vid, IS.c)) end)

  (* Exception Bindings                                                     s, E |- exbind => VE, s' *)

  and evalExBind s E (exbind as ExBind (vid, _, exbind_opt)) =
      (* [Rule 130]  en notin ens of s   s' = s + {en}   <s', E |- exbind => VE, s''> *)
      R "130" (cj "E" (ppExBind exbind) showVE) (fn () =>
      let val en        = freshExName (s, vid)
          val s'        = insertExName (s, en)
          val (VE, s'') = case exbind_opt of NONE => (Map.empty, s') | SOME exbind' => evalExBind s' E exbind'
      in (Map.insert (VE, vid, (ExVal (ExName en), IS.e)), s'') end)

  (* Atomic Patterns                                                        s, E, v |- atpat => VE/FAIL, s' *)

  and evalAtPat s (E, v) WILDCARDAtPat =
      (* [Rule 132] *)
      R "132" (cj ("E, " ^ showVal v) "_" (showF showVE)) (fn () =>
        (RES Map.empty, s))
    | evalAtPat s (E, v) (atpat as SCONAtPat scon) =
      let val which = ref "133" in
      Trace.rule (fn () => !which) (cj ("E, " ^ showVal v) (ppAtPat atpat) (showF showVE)) (fn () =>
        if equal (v, valSCon scon) then
          (* [Rule 133]  v = val(scon) *)
          (RES Map.empty, s)
        else
          (* [Rule 134]  v <> val(scon) *)
          (which := "134"; (FAIL, s)))
      end
    | evalAtPat s (E, v) (atpat as IDAtPat (longvid as (strids, vid))) =
      (* [Rules 135 to 137] *)
      let val which = ref "135" in
      Trace.rule (fn () => !which) (cj ("E, " ^ showVal v) (ppAtPat atpat) (showF showVE)) (fn () =>
        if null strids andalso (case Map.find (VEof E, vid) of NONE => true | SOME (_, is) => is = IS.v) then
          (* [Rule 135]  vid notin Dom(E) or is of E(vid) = v *)
          (RES (Map.singleton (vid, (v, IS.v))), s)
        else
          let val (v', is) = findLongVId (E, longvid)                   (* E(longvid) = (v', is), is <> v *)
          in if equal (v, v') then
               (* [Rule 136]  v = v' *)
               (which := "136"; (RES Map.empty, s))
             else
               (* [Rule 137]  v <> v' *)
               (which := "137"; (FAIL, s))
          end)
      end
    | evalAtPat s (E, v) (atpat as RECORDAtPat patrow_opt) =
      (* [Rule 138] outside N: record patterns *)
      R "138" (cj ("E, " ^ showVal v) (ppAtPat atpat) (showF showVE)) (fn () =>
      let val r = case v of Record r => r | _ => raise Error "runtime type error: record expected"
      in case patrow_opt of NONE => (RES Map.empty, s) | SOME patrow => evalPatRow s (E, r) patrow end)
    | evalAtPat s (E, v) (atpat as PARAtPat pat) =
      (* [Rule 139] *)
      R "139" (cj ("E, " ^ showVal v) (ppAtPat atpat) (showF showVE)) (fn () =>
        evalPat s (E, v) pat)

  (* Pattern Rows                                                           s, E, r |- patrow => VE/FAIL, s'   (outside N) *)

  and evalPatRow s (E, r) DOTSPatRow =
      (* [Rule 140] outside N *)
      R "140" (cj "E, r" "..." (showF showVE)) (fn () =>
        (RES Map.empty, s))
    | evalPatRow s (E, r) (patrow as FIELDPatRow (lab, pat, patrow_opt)) =
      (* [Rules 141 and 142] outside N *)
      let val which = ref "142" in
      Trace.rule (fn () => !which) (cj "E, r" (ppPatRow patrow) (showF showVE)) (fn () =>
      let val v = case List.find (fn (l, _) => l = lab) r of SOME (_, v) => v | NONE => raise Error "runtime type error: label"
      in case evalPat s (E, v) pat of
           (RES VE, s1) =>
             (* [Rule 142] *)
             mapRES (fn VE' => Map.plus (VE, VE'))
                    (case patrow_opt of NONE => (RES Map.empty, s1) | SOME patrow' => evalPatRow s1 (E, r) patrow')
         | (FAIL, s1) =>
             (* [Rule 141] *)
             (which := "141"; (FAIL, s1))
      end)
      end

  (* Patterns                                                               s, E, v |- pat => VE/FAIL, s' *)

  and evalPat s (E, v) (pat as ATPat atpat) =
      (* [Rule 143] *)
      R "143" (cj ("E, " ^ showVal v) (ppPat pat) (showF showVE)) (fn () =>
        evalAtPat s (E, v) atpat)
    | evalPat s (E, v) (pat as CONPat (longvid, atpat)) =
      (* [Rules 144 to 148] -- E(longvid) and the shape of v decide *)
      let val which = ref "144" in
      Trace.rule (fn () => !which) (cj ("E, " ^ showVal v) (ppPat pat) (showF showVE)) (fn () =>
        if longvid <> ([], "ref") then
          case findLongVId (E, longvid) of
            (VId vid, IS.c) =>                                         (* E(longvid) = (vid, c), vid <> ref *)
              (case v of
                 VIdVal (vid', v') =>
                   if vid = vid' then
                     (* [Rule 144]  v = (vid, v') *)
                     evalAtPat s (E, v') atpat
                   else
                     (* [Rule 145]  v notin {vid} x Val *)
                     (which := "145"; (FAIL, s))
               | _ => (which := "145"; (FAIL, s)))
          | (ExVal (ExName en), IS.e) =>                               (* E(longvid) = (en, e) *)
              (case v of
                 ExVal (ExNameVal (en', v')) =>
                   if eqExName (en, en') then
                     (* [Rule 146]  v = (en, v') *)
                     (which := "146"; evalAtPat s (E, v') atpat)
                   else
                     (* [Rule 147]  v notin {en} x Val *)
                     (which := "147"; (FAIL, s))
               | _ => (which := "147"; (FAIL, s)))
          | _ => raise Error ("runtime type error: constructor expected: " ^ ppLong longvid)
        else
          (* [Rule 148]  s(a) = v   s, E, v |- atpat => VE/FAIL, s  /  s, E, a |- ref atpat => VE/FAIL, s *)
          let val _  = which := "148"
              val a  = case v of Addr a => a | _ => raise Error "runtime type error: address expected"
              val v' = valOf (findAddr (s, a))                         (* s(a) = v *)
          in evalAtPat s (E, v') atpat end)
      end
    | evalPat s (E, v) (pat0 as COLONPat (pat, _)) =
      (* omitted [Section 6.1]: types are erased *)
        evalPat s (E, v) pat
    | evalPat s (E, v) (pat0 as ASPat (vid, _, pat)) =
      (* [Rule 149]  E, v |- pat => VE/FAIL  /  E, v |- vid as pat => {vid |-> (v, v)} + VE/FAIL *)
      R "149" (cj ("E, " ^ showVal v) (ppPat pat0) (showF showVE)) (fn () =>
        mapRES (fn VE => Map.insert (VE, vid, (v, IS.v))) (evalPat s (E, v) pat))
end

(* --------------------------------------------------------------------- *)
(* 7.3  Inference rules of the dynamic semantics for Modules (the slice)    *)
(* --------------------------------------------------------------------- *)

structure EvalModule =
struct
  open Syntax DynObj
  structure IS = IdStatus
  val R = EvalCore.R
  val cj = EvalCore.cj
  fun showSE SE = showEnvE (fromSE SE)
  fun showFC F = "{" ^ String.concatWith ", " (List.map (fn (f, ((strid, I), strexp, _)) => f ^ " |-> (" ^ strid ^ " : " ^ showInt I ^ ", " ^ cut (ppStrExp strexp) ^ ", B)") (Map.entries F)) ^ "}"

  fun findFunId (Basis {F, ...}, funid) =
      case Map.find (F, funid) of SOME fc => fc | NONE => raise Error ("runtime error: unknown functor " ^ funid)
  fun findLongStrId (Basis {E, ...}, longstrid) =
      case findLongStrIdE (E, longstrid) of SOME E => E | NONE => raise Error ("runtime error: unknown structure " ^ ppLong longstrid)

  (* Structure Expressions                                                  s, B |- strexp => E, s' *)

  fun evalStrExp s B (strexp as STRUCTStrExp strdec) =
      (* [Rule 150] *)
      R "150" (cj "B" (ppStrExp strexp) showEnvE) (fn () =>
        evalStrDec s B strdec)
    | evalStrExp s B (strexp as IDStrExp longstrid) =
      (* [Rule 151] outside N *)
      R "151" (cj "B" (ppStrExp strexp) showEnvE) (fn () =>
        (findLongStrId (B, longstrid), s))
    | evalStrExp s B (strexp0 as COLONStrExp (strexp, sigexp)) =
      (* [Rule 152] outside N: Inter B |- sigexp => I, E |> I *)
      R "152" (cj "B" (ppStrExp strexp0) showEnvE) (fn () =>
      let val (E, s1) = evalStrExp s B strexp
          val I       = evalSigExp (InterB B) sigexp
      in (cutdown (E, I), s1) end)
    | evalStrExp s B (strexp0 as APPStrExp (funid, strexp)) =
      (* [Rule 154]  B(funid) = (strid : I, strexp', B')   B |- strexp => E   B' + {strid |-> E |> I} |- strexp' => E' *)
      R "154" (cj "B" (ppStrExp strexp0) showEnvE) (fn () =>
      let val ((strid, I), strexp', B') = findFunId (B, funid)
          val (E, s1)  = evalStrExp s B strexp
          val (E', s2) = evalStrExp s1 (plusSEB (B', Map.singleton (strid, cutdown (E, I)))) strexp'
      in (E', s2) end)

  (* Structure-level Declarations                                           s, B |- strdec => E, s'   (outside N) *)

  and evalStrDec s B (strdec as DECStrDec dec) =
      (* [Rule 156] outside N *)
      R "156" (cj "B" (ppStrDec strdec) showEnvE) (fn () =>
        EvalCore.evalDec s (Eof B) dec)
    | evalStrDec s B (strdec as STRUCTUREStrDec strbind) =
      (* [Rule 157] outside N *)
      R "157" (cj "B" (ppStrDec strdec) showEnvE) (fn () =>
      let val (SE, s1) = evalStrBind s B strbind
      in (fromSE SE, s1) end)
    | evalStrDec s B EMPTYStrDec =
      (* [Rule 159] outside N *)
      R "159" (cj "B" "" showEnvE) (fn () =>
        (emptyE, s))
    | evalStrDec s B (strdec as SEQStrDec (strdec1, strdec2)) =
      (* [Rule 160] outside N *)
      R "160" (cj "B" (ppStrDec strdec) showEnvE) (fn () =>
      let val (E1, s1) = evalStrDec s B strdec1
          val (E2, s2) = evalStrDec s1 (plusEB (B, E1)) strdec2
      in (plusE (E1, E2), s2) end)

  (* Structure Bindings                                                     s, B |- strbind => SE, s'   (outside N) *)

  and evalStrBind s B (strbind as StrBind (strid, strexp, strbind_opt)) =
      (* [Rule 161] outside N *)
      R "161" (cj "B" (ppStrBind strbind) showSE) (fn () =>
      let val (E, s1)  = evalStrExp s B strexp
          val (SE, s2) = case strbind_opt of NONE => (Map.empty, s1) | SOME strbind' => evalStrBind s1 B strbind'
      in (Map.insert (SE, strid, E), s2) end)

  (* Interfaces: Inter B [Section 7.2], and IB |- sigexp => I, IB |- spec => I   (outside N) *)

  and InterB (Basis {G, E, ...}) = (G, Inter E)
  and evalSigExp IB (sigexp as SIGSigExp spec) =
      (* [Rule 162] outside N *)
      Trace.rule (fn () => "162") (fn I => "IB |- " ^ cut (ppSigExp sigexp) ^ " => " ^ showInt I) (fn () =>
        evalSpec IB spec)
  and evalSpec IB (spec as VALSpec (vid, _)) =
      (* [Rules 166 and 176] outside N *)
      Trace.rule (fn () => "166") (fn I => "IB |- " ^ cut (ppSpec spec) ^ " => " ^ showInt I) (fn () =>
        fromVI (Map.singleton (vid, IS.v)))
    | evalSpec IB (spec as TYPESpec (_, tycon)) =
      (* [Rules 167 and 177] outside N *)
      Trace.rule (fn () => "167") (fn I => "IB |- " ^ cut (ppSpec spec) ^ " => " ^ showInt I) (fn () =>
        fromTI (Map.singleton (tycon, Map.empty)))
    | evalSpec IB (spec as EQTYPESpec (_, tycon)) =
      (* [Rules 168 and 177] outside N *)
      Trace.rule (fn () => "168") (fn I => "IB |- " ^ cut (ppSpec spec) ^ " => " ^ showInt I) (fn () =>
        fromTI (Map.singleton (tycon, Map.empty)))
    | evalSpec IB EMPTYSpec =
      (* [Rule 174] outside N *)
      Trace.rule (fn () => "174") (fn I => "IB |-  => " ^ showInt I) (fn () =>
        emptyI)
    | evalSpec (IB as (G, I0)) (spec as SEQSpec (spec1, spec2)) =
      (* [Rule 175] outside N *)
      Trace.rule (fn () => "175") (fn I => "IB |- " ^ cut (ppSpec spec) ^ " => " ^ showInt I) (fn () =>
      let val I1 = evalSpec IB spec1
          val I2 = evalSpec (G, plusI (I0, I1)) spec2
      in plusI (I1, I2) end)

  (* Functor Bindings                                                       B |- funbind => F   (outside N: rule 182) *)

  and evalFunBind B (funbind as FunBind (funid, strid, sigexp, strexp, funbind_opt)) =
      (* [Rule 182] outside N: Inter B |- sigexp => I; {funid |-> (strid : I, strexp, B)} *)
      Trace.rule (fn () => "182") (fn F => "B |- " ^ cut (ppFunBind funbind) ^ " => " ^ showFC F) (fn () =>
      let val I = evalSigExp (InterB B) sigexp
          val F = case funbind_opt of NONE => Map.empty | SOME funbind' => evalFunBind B funbind'
      in Map.insert (F, funid, ((strid, I), strexp, B)) end)
end

(* --------------------------------------------------------------------- *)
(* Appendix C / D  The initial bases (the slice N's programs need)           *)
(* --------------------------------------------------------------------- *)

structure Initial =
struct
  open Syntax
  structure IS = IdStatus
  structure S = StatObj
  structure D = DynObj

  (* Static *)
  val a = S.tyvar "'a"   val eqa = S.tyvar "''a"
  val VE0 : S.ValEnv =
      List.foldl (fn ((vid, sigma, is), VE) => Map.insert (VE, vid, (sigma, is))) Map.empty
        [ ("true",  ([], S.tauBool), IS.c)
        , ("false", ([], S.tauBool), IS.c)
        , ("nil",   (["'a"], S.tauList a), IS.c)
        , ("::",    (["'a"], S.fnT (S.tupleT [a, S.tauList a], S.tauList a)), IS.c)
        , ("ref",   (["'a"], S.fnT (a, S.tauRef a)), IS.c)
        , (":=",    (["'a"], S.fnT (S.tupleT [S.tauRef a, a], S.tauUnit)), IS.v)
        , ("Match", ([], S.tauExn), IS.e)
        , ("Bind",  ([], S.tauExn), IS.e)
        , ("=",     (["''a"], S.fnT (S.tupleT [eqa, eqa], S.tauBool)), IS.v)
        , ("+",     ([], S.fnT (S.tupleT [S.tauInt, S.tauInt], S.tauInt)), IS.v)
        , ("-",     ([], S.fnT (S.tupleT [S.tauInt, S.tauInt], S.tauInt)), IS.v)
        , ("*",     ([], S.fnT (S.tupleT [S.tauInt, S.tauInt], S.tauInt)), IS.v)
        , ("<",     ([], S.fnT (S.tupleT [S.tauInt, S.tauInt], S.tauBool)), IS.v)
        , ("^",     ([], S.fnT (S.tupleT [S.tauString, S.tauString], S.tauString)), IS.v)
        , ("print", ([], S.fnT (S.tauString, S.tauUnit)), IS.v) ]
  fun sub VE vids = List.foldl (fn (vid, acc) => Map.insert (acc, vid, valOf (Map.find (VE, vid)))) Map.empty vids
  val TE0 : S.TyEnv =
      List.foldl (fn ((tycon, theta, VE), TE) => Map.insert (TE, tycon, (theta, VE))) Map.empty
        [ ("int",    ([], S.tauInt), Map.empty)
        , ("string", ([], S.tauString), Map.empty)
        , ("unit",   ([], S.tauUnit), Map.empty)
        , ("bool",   ([], S.tauBool), sub VE0 ["true", "false"])
        , ("list",   (["'a"], S.tauList a), sub VE0 ["nil", "::"])
        , ("ref",    (["'a"], S.tauRef a), sub VE0 ["ref"])
        , ("exn",    ([], S.tauExn), Map.empty) ]
  val SE0 : S.StrEnv =
      Map.singleton ("Int", S.Env (Map.empty, Map.empty,
                       Map.singleton ("toString", (([], S.fnT (S.tauInt, S.tauString)), IS.v))))
  val E0 = S.Env (SE0, TE0, VE0)
  val B0 : S.Basis = {T = [S.tInt, S.tString, S.tBool, S.tList, S.tRef, S.tExn, S.tUnit], F = Map.empty, G = Map.empty, E = E0}
  val _ = S.initialStamps := !S.tyNameCounter

  (* Dynamic *)
  val VE0d : D.ValEnv =
      List.foldl (fn ((vid, v, is), VE) => Map.insert (VE, vid, (v, is))) Map.empty
        [ ("true", D.VId "true", IS.c), ("false", D.VId "false", IS.c)
        , ("nil", D.VId "nil", IS.c), ("::", D.VId "::", IS.c)
        , ("ref", D.VId "ref", IS.c), (":=", D.Assign, IS.v)
        , ("Match", D.ExVal (D.ExName EvalCore.enMatch), IS.e), ("Bind", D.ExVal (D.ExName EvalCore.enBind), IS.e)
        , ("=", D.BasVal "=", IS.v), ("+", D.BasVal "+", IS.v), ("-", D.BasVal "-", IS.v), ("*", D.BasVal "*", IS.v)
        , ("<", D.BasVal "<", IS.v), ("^", D.BasVal "^", IS.v), ("print", D.BasVal "print", IS.v) ]
  fun subd VE vids = List.foldl (fn (vid, acc) => Map.insert (acc, vid, valOf (Map.find (VE, vid)))) Map.empty vids
  val TE0d : D.ValEnv Map.map =
      List.foldl (fn ((tycon, VE), TE) => Map.insert (TE, tycon, VE)) Map.empty
        [ ("int", Map.empty), ("string", Map.empty), ("unit", Map.empty), ("exn", Map.empty)
        , ("bool", subd VE0d ["true", "false"]), ("list", subd VE0d ["nil", "::"]), ("ref", subd VE0d ["ref"]) ]
  val SE0d = Map.singleton ("Int", D.Env (Map.empty, Map.empty, Map.singleton ("toString", (D.BasVal "Int.toString", IS.v))))
  val E0d = D.Env (SE0d, TE0d, VE0d)
  val B0d = D.Basis {F = Map.empty, G = Map.empty, E = E0d}
  val s0 : D.State = {mem = [], ens = [EvalCore.enBind, EvalCore.enMatch]}

  (* The rest of the slice as SML source, elaborated and evaluated by the rules above *)
  local open Derived in
  val prelude =
      DECS [ VAL (pvar "not", FNExp (match [(pvar "true", id "false"), (pvar "false", id "true")]))
           , FUN ("length", pvar "l",
                  CASE (id "l", match [ (pvar "nil", int 0)
                                      , (INFIXPat (ATPat WILDCARDAtPat, "::", pvar "xs"), INFIX (int 1, "+", app (id "length", IDAtExp ([], "xs")))) ]))
           , FUN ("map", pvar "f",
                  FNExp (match [ (pvar "nil", id "nil")
                               , (INFIXPat (pvar "x", "::", pvar "xs"),
                                  INFIX (app (id "f", IDAtExp ([], "x")), "::", app (app (id "map", IDAtExp ([], "f")), IDAtExp ([], "xs")))) ])) ]
  end
end

(* --------------------------------------------------------------------- *)
(* LaTeX: there is nothing to typeset from. The rule IS the code. The     *)
(* book's text can only ride along as a comment beside the clause; this   *)
(* extracts the `(*@rule n ... @*)` blocks above from this very source    *)
(* file and typesets them. Nothing checks that comment and clause agree.  *)
(* --------------------------------------------------------------------- *)

structure Latex =
struct
  fun readFile path =
      let val f = TextIO.openIn path val s = TextIO.inputAll f in TextIO.closeIn f; s end
  fun lines s = String.fields (fn c => c = #"\n") s
  fun trim s = Substring.string (Substring.dropr Char.isSpace (Substring.dropl Char.isSpace (Substring.full s)))
  fun block (n, src) =
      let val ls = lines src
          fun skip [] = []
            | skip (l :: r) = if trim l = "(*@rule " ^ n then take r else skip r
          and take [] = []
            | take (l :: r) = if trim l = "@*)" then [] else trim l :: take r
      in skip ls end
  fun tok "|-" = "\\vdash" | tok "=>" = "\\Rightarrow" | tok "inter" = "\\cap" | tok "union" = "\\cup"
    | tok "notin" = "\\notin" | tok "subset" = "\\subseteq" | tok "{}" = "\\emptyset" | tok "(+)" = "\\oplus"
    | tok ">=" = "\\geq" | tok ">" = "\\succ" | tok "in" = "\\;\\mathrm{in}\\;" | tok "val" = "\\mathbf{val}"
    | tok t = t
  fun tex line = String.concatWith " " (List.map tok (String.tokens Char.isSpace line))
  fun render (n, src) =
      case block (n, src) of
        [] => "% rule " ^ n ^ ": no (*@rule " ^ n ^ " ... @*) comment found in the source"
      | ls =>
          let val (prem, concl) = let fun split ([], acc) = (rev acc, [])
                                        | split ("---" :: r, acc) = (rev acc, r)
                                        | split (l :: r, acc) = split (r, l :: acc)
                                  in split (ls, []) end
          in "\\inferrule[" ^ n ^ "]{" ^ String.concatWith " \\\\ " (List.map tex prem) ^ "}{" ^ String.concatWith " " (List.map tex concl) ^ "}" end
end

(* --------------------------------------------------------------------- *)
(* Main: five programs (plus one for the Modules slice), each elaborated     *)
(* then evaluated, with the derivation trace                                *)
(* --------------------------------------------------------------------- *)

structure Main =
struct
  open Syntax Derived
  structure S = StatObj
  structure D = DynObj

  fun say s = print (s ^ "\n")

  (* The program loop: rules 87 (static) and 184/186 (dynamic), outside N *)
  fun runTopDec ((B, Bd, s), STRDECTopDec strdec) =
      let val E  = ElabModule.elabStrDec B strdec                    (* [Rule 87] B |- strdec => E *)
          val B' = S.oplusEB (B, E)
          val (Ed, s') = EvalModule.evalStrDec s Bd strdec            (* [Rule 184] s, B |- strdec => E, s' *)
          val Bd' = D.plusEB (Bd, Ed)
      in say ("  static : " ^ S.showEnvE E); say ("  dynamic: " ^ D.showEnvE Ed); (B', Bd', s') end
    | runTopDec ((B, Bd, s), FUNDECTopDec funbind) =
      let val F  = ElabModule.elabFunBind B funbind                  (* [Rule 85/87] *)
          val Fd = EvalModule.evalFunBind Bd funbind                  (* [Rule 183/186] *)
      in say ("  static : " ^ ElabModule.showF F); say ("  dynamic: " ^ EvalModule.showFC Fd)
       ; (S.plusFB (B, F), D.plusFB (Bd, Fd), s) end

  fun runProgram name (state as (B, Bd, s)) topdecs =
      ( say ""; say ("==== " ^ name ^ " ====")
      ; Trace.count := 0
      ; let val r = List.foldl (fn (td, st) => runTopDec (st, td)) state topdecs
                    handle D.Pack (e, s') => (say ("  uncaught exception " ^ D.showPack e); (B, Bd, s'))
                         | Error msg => (say ("  error: " ^ msg); state)
        in say ("  (" ^ Int.toString (!Trace.count) ^ " rule instances)"); r end )

  val dec = STRDECTopDec o DECStrDec

  (* 1. let-polymorphism: rules 15, 25, 34, 2 (instantiation), 3, 6, 8 *)
  val p1 = [ dec (VAL (pvar "id", FNExp (match [(pvar "x", id "x")])))
           , dec (VAL (pvar "p", ATExp (TUPLE [app (id "id", SCONAtExp (INTscon 1)), app (id "id", IDAtExp ([], "true"))]))) ]
  (* 2. a datatype and a case: rules 17/28/29, 116/128/144 (and 35, 41, 136, 145) *)
  val p2 = [ dec (DATATYPEDec (DatBind (["'a"], "opt", ConBind ("None", NONE, SOME (ConBind ("Some", SOME (VARTy "'a"), NONE))), NONE)))
           , dec (VAL (pvar "x", app (id "Some", SCONAtExp (INTscon 3))))
           , dec (VAL (pvar "y", CASE (id "x", match [(pvar "None", int 0), (pcon ("Some", IDAtPat ([], "n")), id "n")]))) ]
  (* 3. an exception raised and handled: rules 20/30/119/130/107/105-106 (and 146, 104) *)
  val p3 = [ dec (EXCEPTIONDec (ExBind ("E", SOME (tycon "int"), NONE)))
           , dec (VAL (pvar "r", HANDLEExp (ATExp (atom (RAISEExp (app (id "E", SCONAtExp (INTscon 7))))),
                                            match [(pcon ("E", IDAtPat ([], "n")), INFIX (id "n", "+", int 1))])))
           , dec (VAL (pvar "r2", HANDLEExp (ATExp (atom (INFIX (int 1, "+", int 1))),
                                             match [(pcon ("E", IDAtPat ([], "n")), int 0)]))) ]
  (* 4. a ref cell: rules 99, 100, 148 (and 41 with ref) *)
  val p4 = [ dec (VAL (pvar "c", app (id "ref", SCONAtExp (INTscon 0))))
           , dec (VAL (pvar "u", INFIX (id "c", ":=", int 1)))
           , dec (VAL (pvar "v", CASE (id "c", match [(pcon ("ref", IDAtPat ([], "x")), id "x")]))) ]
  (* 5. a one-clause fun, recursion via rec: rules 26/126/102 (and the derived forms fun, if) *)
  val p5 = [ dec (FUN ("fact", pvar "n", IF (INFIX (id "n", "<", int 1), int 1,
                                             INFIX (id "n", "*", app (id "fact", atom (INFIX (id "n", "-", int 1)))))))
           , dec (VAL (pvar "f5", app (id "fact", SCONAtExp (INTscon 5)))) ]
  (* 6. the Modules slice: rules 86, 50, 52, 54; 182, 150, 152, 154 *)
  val sigTX = SIGSigExp (SPECS [TYPESpec ([], "t"), VALSpec ("x", tycon "t")])
  val p6 = [ FUNDECTopDec (FunBind ("F", "X", sigTX, STRUCTStrExp (DECStrDec (VAL (pvar "y", longid (["X"], "x")))), NONE))
           , STRDECTopDec (STRUCTUREStrDec (StrBind ("S",
               COLONStrExp (STRUCTStrExp (STRDECS [ DECStrDec (DATATYPEDec (DatBind ([], "t", ConBind ("A", NONE, NONE), NONE)))
                                                  , DECStrDec (VAL (pvar "x", id "A")) ]), sigTX), NONE)))
           , STRDECTopDec (STRUCTUREStrDec (StrBind ("R", APPStrExp ("F", IDStrExp ([], "S")), NONE)))
           , dec (VAL (pvar "z", longid (["R"], "y"))) ]

  fun main () =
      let val _ = say "N-P4-hamlet: the fragment N as a shallow embedding; derivation trace follows"
          (* the prelude: not, length, map as source, trace off *)
          val _ = Trace.enabled := false
          val st0 = runTopDec ((Initial.B0, Initial.B0d, Initial.s0), dec Initial.prelude)
          val _ = Trace.enabled := true
          val st1 = runProgram "1. let-polymorphism: val id = fn x => x; val p = (id 1, id true)" st0 p1
          val st2 = runProgram "2. datatype 'a opt = None | Some of 'a; val x = Some 3; val y = case x of None => 0 | Some n => n" st1 p2
          val st3 = runProgram "3. exception E of int; val r = (raise E 7) handle E n => n + 1; val r2 = (1 + 1) handle E n => 0" st2 p3
          val st4 = runProgram "4. val c = ref 0; val u = c := 1; val v = case c of ref x => x" st3 p4
          val st5 = runProgram "5. fun fact n = if n < 1 then 1 else n * fact (n - 1); val f5 = fact 5" st4 p5
          val st6 = runProgram "6. functor F (X : sig type t val x : t end) = struct val y = X.x end; structure S = struct ... end : sig ... end; structure R = F (S); val z = R.y" st5 p6
          val (_, _, sEnd) = st6
          val _ = say ""
          val _ = say ("final state: " ^ D.showState sEnd)
          val src = case CommandLine.arguments () of (p :: _) => p | [] => "N-P4-hamlet.sml"
          val _ = say ""
          val _ = say "==== LaTeX of rules 15 and 54, extracted from the (*@rule n ... @*) comments ===="
          val _ = (let val text = Latex.readFile src
                   in say (Latex.render ("15", text)); say (Latex.render ("54", text)) end
                   handle _ => say ("(source file " ^ src ^ " not readable: pass its path as the first argument)"))
      in () end
end

val _ = Main.main ()
