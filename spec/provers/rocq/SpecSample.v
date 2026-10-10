(* SpecSample.v -- the hand translation target of the Rocq backend (docs/plans/specification.md, D8, M9):
   the object datatypes and the grammar of spec/generated/hol/SpecObjScript.sml, the operations rules 1-3
   reach, and rules 1, 2, 3 (with 3.1, its option instance) of SpecRulesScript.sml, translated by hand into
   Rocq's idiom; rule 6 (with 6.1) is included so that the inductive block is mutual, as the whole export is.
   What this fixes for the backend (spec/provers/README.md records the decisions):
     the datatypes      Inductive, nested through list/prod/option, the grammar as one mutual block;
     a builtin          Parameter (uninterpreted);
     a judgement whose rules are not chosen   Parameter, of sort Prop;
     a map lookup premise   lookupMap ... = Some (...), an equation in Prop;
     a side condition   the predicate's Prop form (generalises, subsetSet, notin), or `b = true` for a
                        boolean operation;
     the rules          one `Inductive ... : ... -> Prop` per judgement, mutual by `with`, every variable
                        bound by the clause's forall (Rocq does not generalise free variables as HOL4 and
                        Isabelle do), unannotated so that a metavariable named like its type cannot shadow it.
   Check: ulimit -v 3000000; nice -n 19 timeout 600 coqc -Q . Spec SpecSample.v   (after SpecPrelude.v) *)
From Stdlib Require Import List Bool String PeanoNat.
From Spec Require Import SpecPrelude.
Import ListNotations.
Open Scope string_scope.
(* Rocq 9.3 warns (register-all) for every datatype nested through list, prod or option unless their
   induction schemes are registered once; the backend emits these three lines before the datatypes *)
Scheme All for list.
Scheme All for prod.
Scheme All for option.

(* the identifier classes (2.4) *)
Definition scon : Type := string * string.
Definition longvid : Type := list string * string.
Definition lab : Type := string.
Definition tycon : Type := string.
Definition tyvar : Type := string.
Definition vid : Type := string.
Definition longtycon : Type := list string * string.
Definition longstrid : Type := list string * string.
Definition strid : Type := string.

(* TyName t with arity : nat, equality : bool *)
Inductive tyname : Type :=
  | TyName : atom -> nat -> bool -> tyname.
Definition stamp (t : tyname) : atom := match t with TyName s _ _ => s end.
Definition arity (t : tyname) : nat := match t with TyName _ a0 _ => a0 end.
Definition equality (t : tyname) : bool := match t with TyName _ _ a1 => a1 end.
#[export] Instance EqDec_tyname : EqDec tyname.
Proof. intros x y; decide equality; apply eq_dec. Defined.

(* Type tau ::= alpha "type variable" *)
Inductive semtype : Type :=
  | Type_tyvar : string -> semtype
  | Type_rec : list (string * semtype) -> semtype
  | Type_arrow : semtype -> semtype -> semtype
  | Type_con : list semtype -> tyname -> semtype.

(* TypeScheme sigma ::= forall alpha^(k). tau *)
Inductive typescheme : Type :=
  | TypeScheme_forall : list string -> semtype -> typescheme.

(* IdStatus is ::= #c | #e | #v *)
Inductive idstatus : Type :=
  | IdStatus_c
  | IdStatus_e
  | IdStatus_v.

(* TypeFcn theta ::= Lambda alpha^(k). tau *)
Inductive typefcn : Type :=
  | TypeFcn_Lambda : list string -> semtype -> typefcn.

(* Env E = SE, TE, VE *)
Inductive env : Type :=
  | Env : list (string * env) -> list (string * (typefcn * list (string * (typescheme * idstatus)))) ->
          list (string * (typescheme * idstatus)) -> env.

(* Context C = T, U, E *)
Inductive context : Type :=
  | Context : list tyname -> list string -> env -> context.

Definition rowtype : Type := list (string * semtype).
Definition valenv : Type := list (string * (typescheme * idstatus)).
Definition tyenv : Type := list (string * (typefcn * list (string * (typescheme * idstatus)))).
Definition tyvarset : Type := list string.
Definition tynameset : Type := list tyname.
Definition strenv : Type := list (string * env).
Definition tystr : Type := typefcn * list (string * (typescheme * idstatus)).

(* the grammar (2.8, Figures 3 and 4): one mutual block; `match` is a Rocq keyword, so the class is match_ *)
Inductive atexp : Type :=
  | Atexp_scon : scon -> atexp
  | Atexp_longvid : longvid -> atexp
  | Atexp_lb_exprow_rb : option exprow -> atexp
  | Atexp_let_dec_in_exp_end : dec -> exp -> atexp
  | Atexp_lp_exp_rp : exp -> atexp
with exprow : Type :=
  | Exprow_lab_eq_exp_comma_exprow : string -> exp -> option exprow -> exprow
with exp : Type :=
  | Exp_atexp : atexp -> exp
  | Exp_exp_atexp : exp -> atexp -> exp
  | Exp_exp_vid_exp : exp -> string -> exp -> exp
  | Exp_exp_colon_ty : exp -> ty -> exp
  | Exp_exp_handle_match : exp -> match_ -> exp
  | Exp_raise_exp : exp -> exp
  | Exp_fn_match : match_ -> exp
with match_ : Type :=
  | Match_mrule_bar_match : mrule -> option match_ -> match_
with mrule : Type :=
  | Mrule_pat_darrow_exp : pat -> exp -> mrule
with dec : Type :=
  | Dec_val_tyvarseq_valbind : list string -> valbind -> dec
  | Dec_type_typbind : typbind -> dec
  | Dec_datatype_datbind : datbind -> dec
  | Dec_datatype_tycon_eq_datatype_longtycon : string -> longtycon -> dec
  | Dec_abstype_datbind_with_dec_end : datbind -> dec -> dec
  | Dec_exception_exbind : exbind -> dec
  | Dec_local_dec_in_dec_end : dec -> dec -> dec
  | Dec_open_longstrid_dots_longstridn : list longstrid -> dec
  | Dec_empty : dec
  | Dec_dec_semi_dec : dec -> dec -> dec
  | Dec_infix_d_vid_dots_vidn : list string -> dec
  | Dec_infixr_d_vid_dots_vidn : list string -> dec
  | Dec_nonfix_vid_dots_vidn : list string -> dec
with valbind : Type :=
  | Valbind_pat_eq_exp_and_valbind : pat -> exp -> option valbind -> valbind
  | Valbind_rec_valbind : valbind -> valbind
with datbind : Type :=
  | Datbind_tyvarseq_tycon_eq_conbind_and_datbind : list string -> string -> conbind -> option datbind -> datbind
with conbind : Type :=
  | Conbind_vid_of_ty_bar_conbind : string -> option ty -> option conbind -> conbind
with ty : Type :=
  | Ty_tyvar : string -> ty
  | Ty_lb_tyrow_rb : option tyrow -> ty
  | Ty_tyseq_longtycon : list ty -> longtycon -> ty
  | Ty_ty_arrow_ty : ty -> ty -> ty
  | Ty_lp_ty_rp : ty -> ty
with pat : Type :=
  | Pat_atpat : atpat -> pat
  | Pat_longvid_atpat : longvid -> atpat -> pat
  | Pat_pat_vid_pat : pat -> string -> pat -> pat
  | Pat_pat_colon_ty : pat -> ty -> pat
  | Pat_vid_colon_ty_as_pat : string -> option ty -> pat -> pat
with exbind : Type :=
  | Exbind_vid_of_ty_and_exbind : string -> option ty -> option exbind -> exbind
  | Exbind_vid_eq_longvid_and_exbind : string -> longvid -> option exbind -> exbind
with typbind : Type :=
  | Typbind_tyvarseq_tycon_eq_ty_and_typbind : list string -> string -> ty -> option typbind -> typbind
with tyrow : Type :=
  | Tyrow_lab_colon_ty_comma_tyrow : string -> ty -> option tyrow -> tyrow
with atpat : Type :=
  | Atpat_wildcard : atpat
  | Atpat_scon : scon -> atpat
  | Atpat_longvid : longvid -> atpat
  | Atpat_lb_patrow_rb : option patrow -> atpat
  | Atpat_lp_pat_rp : pat -> atpat
with patrow : Type :=
  | Patrow_dots : patrow
  | Patrow_lab_eq_pat_comma_patrow : string -> pat -> option patrow -> patrow.
Definition tyvarseq : Type := list string.
Definition tyseq : Type := list ty.

(* ---- the builtins the prelude leaves uninterpreted (D8): type(scon), exn, ref ---- *)
Parameter type_of_scon : scon -> semtype.
Parameter exn : semtype.
Parameter tyname_ref : tyname.

(* ---- 4.3 projection, injection and modification ---- *)
Definition T_of_Context (C_ : context) : list tyname := match C_ with Context T_ _ _ => T_ end.
Definition U_of_Context (C_ : context) : list string := match C_ with Context _ U _ => U end.
Definition E_of_Context (C_ : context) : env := match C_ with Context _ _ E => E end.
Definition SE_of_Env (E : env) : strenv := match E with Env SE _ _ => SE end.
Definition TE_of_Env (E : env) : tyenv := match E with Env _ TE _ => TE end.
Definition VE_of_Env (E : env) : valenv := match E with Env _ _ VE => VE end.
Definition scheme_of_Type (tau : semtype) : typescheme := TypeScheme_forall [] tau.   (* 4.5: tau is forall (). tau *)
Definition same_tyname (t t' : tyname) : bool := Nat.eqb (stamp t) (stamp t').        (* a name is its stamp *)

(* lookup: E(strid1.....stridk.vid) = (VE of (SE of ... (SE of E)(strid1) ...)(stridk))(vid); C(x) = (E of C)(x) *)
Fixpoint lookup_strpath (E : env) (path : list string) : option env :=
  match path with
  | [] => Some E
  | strid :: path' =>
      match lookupMap (SE_of_Env E) strid with None => None | Some E' => lookup_strpath E' path' end
  end.
Definition lookup_LongVId_Env (E : env) (lv : longvid) : option (typescheme * idstatus) :=
  let (path, vid) := lv in
  match lookup_strpath E path with None => None | Some E' => lookupMap (VE_of_Env E') vid end.
Definition lookup_LongVId_Context (C_ : context) (lv : longvid) : option (typescheme * idstatus) :=
  lookup_LongVId_Env (E_of_Context C_) lv.
Definition lookup_VId_Context (C_ : context) (vid : string) : option (typescheme * idstatus) :=
  lookupMap (VE_of_Env (E_of_Context C_)) vid.
Definition lookup_LongTyCon_Context (C_ : context) (lt : longtycon) : option tystr :=
  let (path, tycon) := lt in
  match lookup_strpath (E_of_Context C_) path with None => None | Some E' => lookupMap (TE_of_Env E') tycon end.

(* ---- 4.4 equality types and substitution: the two operations rule 2's `sigma > tau` needs ----
   HOL4 recurses on `Type_rec row` and `Type_con taus t` for the tails, which its termination prover accepts;
   Rocq's guard wants a structural argument, and in a mutual Fixpoint it does not see `tau` through the pair
   inside the list ("principal argument equal to tau instead of row'"), so the recursion over each nested list
   is an inner `fix` closure, which the guard checks against the outer argument. *)
Definition tyvar_admits_eq (a : string) : bool := String.eqb (substring 0 2 a) "''".   (* two primes (2.4) *)
Definition eq_tyvar (a : string) : string := if tyvar_admits_eq a then a else String.append "'" a.
Fixpoint admits_eq_Type (tau : semtype) : bool :=
  match tau with
  | Type_tyvar a => tyvar_admits_eq a
  | Type_rec row =>
      (fix go (row : list (string * semtype)) : bool :=
         match row with
         | [] => true
         | (_, tau) :: row' => admits_eq_Type tau && go row'
         end) row
  | Type_arrow _ _ => false
  | Type_con taus t =>
      (fix go (taus : list semtype) : bool :=
         match taus with
         | [] => equality t
         | tau :: taus' => same_tyname t tyname_ref || (admits_eq_Type tau && go taus')
         end) taus
  end.
Fixpoint subst_Type (sub : list (string * semtype)) (tau : semtype) : semtype :=   (* tau{tau^(k)/alpha^(k)} *)
  match tau with
  | Type_tyvar a => match lookupMap sub a with None => Type_tyvar a | Some tau' => tau' end
  | Type_rec row =>
      Type_rec ((fix go (row : list (string * semtype)) : list (string * semtype) :=
                   match row with
                   | [] => []
                   | (lab, tau) :: row' => (lab, subst_Type sub tau) :: go row'
                   end) row)
  | Type_arrow tau1 tau2 => Type_arrow (subst_Type sub tau1) (subst_Type sub tau2)
  | Type_con taus t =>
      Type_con ((fix go (taus : list semtype) : list semtype :=
                   match taus with
                   | [] => []
                   | tau :: taus' => subst_Type sub tau :: go taus'
                   end) taus) t
  end.

(* ---- 4.5 sigma > tau': a Prop (it quantifies); the boolean operations it uses are lifted with `= true`.
   String.length shadows List.length once String is imported after List, so the list one is qualified ---- *)
Definition generalises (sigma : typescheme) (tau' : semtype) : Prop :=
  match sigma with
  | TypeScheme_forall alphas tau =>
      exists taus : list semtype, List.length taus = List.length alphas /\ tau' = subst_Type (combine alphas taus) tau /\
        Forall (fun au => tyvar_admits_eq (fst au) = true -> admits_eq_Type (snd au) = true) (combine alphas taus)
  end.

(* ---- the rules ---- *)
Parameter elab_exp : context -> exp -> semtype -> Prop.   (* static/exp: no rule chosen in this sample *)

Inductive elab_atexp : context -> atexp -> semtype -> Prop :=
  (* rule 1 "special constant"
       C |- scon => type(scon) *)
  | rule_1 : forall C_ scon,
      elab_atexp C_ (Atexp_scon scon) (type_of_scon scon)

  (* rule 2 "value identifier"
       C(longvid) = (sigma, is)      sigma > tau
       C |- longvid => tau *)
  | rule_2 : forall C_ longvid tau sigma is_,
      lookup_LongVId_Context C_ longvid = Some (sigma, is_) ->
      generalises sigma tau ->
      elab_atexp C_ (Atexp_longvid longvid) tau

  (* rule 3 "record"
       <C |- exprow => rho>
       C |- { <exprow> } => {} <+ rho> in Type *)
  | rule_3 : forall C_,
      elab_atexp C_ (Atexp_lb_exprow_rb None) (Type_rec [])

  (* rule 3.1 "record" (the options as instance 1) *)
  | rule_3_1 : forall C_ exprow rho,
      elab_exprow C_ exprow rho ->
      elab_atexp C_ (Atexp_lb_exprow_rb (Some exprow)) (Type_rec (plusMap [] rho))

with elab_exprow : context -> exprow -> rowtype -> Prop :=
  (* rule 6 "expression row"
       C |- exp => tau      <C |- exprow => rho>
       C |- lab = exp <, exprow> => {lab |-> tau} <+ rho> *)
  | rule_6 : forall C_ lab exp tau,
      elab_exp C_ exp tau ->
      elab_exprow C_ (Exprow_lab_eq_exp_comma_exprow lab exp None) [(lab, tau)]

  (* rule 6.1 "expression row" (the options as instance 1) *)
  | rule_6_1 : forall C_ lab exp exprow tau rho,
      elab_exp C_ exp tau ->
      elab_exprow C_ exprow rho ->
      elab_exprow C_ (Exprow_lab_eq_exp_comma_exprow lab exp (Some exprow)) (plusMap [(lab, tau)] rho).

(* the mutual induction principle the replay and the metatheory will use *)
Scheme elab_atexp_mut := Minimality for elab_atexp Sort Prop
  with elab_exprow_mut := Minimality for elab_exprow Sort Prop.

(* a derivation, the shape of the replay: {} : {} in the empty context *)
Example derivation_rule_3 : elab_atexp (Context [] [] (Env [] [] [])) (Atexp_lb_exprow_rb None) (Type_rec []).
Proof. apply rule_3. Qed.
