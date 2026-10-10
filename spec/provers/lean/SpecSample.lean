/- SpecSample.lean -- the hand translation target of the Lean 4 backend (docs/plans/specification.md, D8, M9):
   the object datatypes and the grammar of spec/generated/hol/SpecObjScript.sml, the operations rules 1-3
   reach, and rules 1, 2, 3 (with 3.1, its option instance) of SpecRulesScript.sml, translated by hand into
   Lean's idiom; rule 6 (with 6.1) is included so that the inductive block is mutual, as the whole export is.
   What this fixes for the backend (spec/provers/README.md records the decisions):
     the datatypes      inductive, nested through List/Prod/Option, the grammar as one `mutual` block;
                        constructors live in the type's namespace, so one `open` line makes HOL4's names usable;
     a builtin          opaque with an Inhabited instance (uninterpreted, as HOL4's new_constant; an axiom
                        would stop the code generator);
     a judgement whose rules are not chosen   opaque, of sort Prop;
     a map lookup premise   lookupMap ... = some (...), an equation in Prop;
     a side condition   the predicate's Prop form (generalises, subsetSet, notin), or `b = true` for a
                        boolean operation;
     the rules          one `inductive ... : ... → Prop` per judgement, mutual by `mutual ... end`, every
                        variable bound by the constructor's ∀ (autoImplicit is off), unannotated so that a
                        metavariable named like its type cannot shadow it.
   Check: ulimit -v 3000000; nice -n 19 timeout 600 lean -j1 -s 1024 SpecSample.lean
          with LEAN_PATH naming the directory that holds SpecPrelude.olean (Lean 4.34.1, Init only) -/
import SpecPrelude
set_option autoImplicit false

-- the identifier classes (2.4)
abbrev scon : Type := String × String
abbrev longvid : Type := List String × String
abbrev lab : Type := String
abbrev tycon : Type := String
abbrev tyvar : Type := String
abbrev vid : Type := String
abbrev longtycon : Type := List String × String
abbrev longstrid : Type := List String × String
abbrev strid : Type := String

-- TyName t with arity : nat, equality : bool
inductive tyname : Type
  | TyName : atom → Nat → Bool → tyname
  deriving DecidableEq, Inhabited
def stamp : tyname → atom | .TyName s _ _ => s
def arity : tyname → Nat | .TyName _ a0 _ => a0
def equality : tyname → Bool | .TyName _ _ a1 => a1

-- Type tau ::= alpha "type variable"
inductive semtype : Type
  | Type_tyvar : String → semtype
  | Type_rec : List (String × semtype) → semtype
  | Type_arrow : semtype → semtype → semtype
  | Type_con : List semtype → tyname → semtype
  deriving Inhabited

-- TypeScheme sigma ::= forall alpha^(k). tau
inductive typescheme : Type
  | TypeScheme_forall : List String → semtype → typescheme

-- IdStatus is ::= #c | #e | #v
inductive idstatus : Type
  | IdStatus_c
  | IdStatus_e
  | IdStatus_v
  deriving DecidableEq

-- TypeFcn theta ::= Lambda alpha^(k). tau
inductive typefcn : Type
  | TypeFcn_Lambda : List String → semtype → typefcn

-- Env E = SE, TE, VE
inductive env : Type
  | Env : List (String × env) → List (String × (typefcn × List (String × (typescheme × idstatus)))) →
          List (String × (typescheme × idstatus)) → env

-- Context C = T, U, E
inductive context : Type
  | Context : List tyname → List String → env → context

abbrev rowtype : Type := List (String × semtype)
abbrev valenv : Type := List (String × (typescheme × idstatus))
abbrev tyenv : Type := List (String × (typefcn × List (String × (typescheme × idstatus))))
abbrev tyvarset : Type := List String
abbrev tynameset : Type := List tyname
abbrev strenv : Type := List (String × env)
abbrev tystr : Type := typefcn × List (String × (typescheme × idstatus))

-- the grammar (2.8, Figures 3 and 4): one mutual block; `match` is a Lean keyword, so the class is match_
mutual
inductive atexp : Type
  | Atexp_scon : scon → atexp
  | Atexp_longvid : longvid → atexp
  | Atexp_lb_exprow_rb : Option exprow → atexp
  | Atexp_let_dec_in_exp_end : dec → exp → atexp
  | Atexp_lp_exp_rp : exp → atexp
inductive exprow : Type
  | Exprow_lab_eq_exp_comma_exprow : String → exp → Option exprow → exprow
inductive exp : Type
  | Exp_atexp : atexp → exp
  | Exp_exp_atexp : exp → atexp → exp
  | Exp_exp_vid_exp : exp → String → exp → exp
  | Exp_exp_colon_ty : exp → ty → exp
  | Exp_exp_handle_match : exp → match_ → exp
  | Exp_raise_exp : exp → exp
  | Exp_fn_match : match_ → exp
inductive match_ : Type
  | Match_mrule_bar_match : mrule → Option match_ → match_
inductive mrule : Type
  | Mrule_pat_darrow_exp : pat → exp → mrule
inductive dec : Type
  | Dec_val_tyvarseq_valbind : List String → valbind → dec
  | Dec_type_typbind : typbind → dec
  | Dec_datatype_datbind : datbind → dec
  | Dec_datatype_tycon_eq_datatype_longtycon : String → longtycon → dec
  | Dec_abstype_datbind_with_dec_end : datbind → dec → dec
  | Dec_exception_exbind : exbind → dec
  | Dec_local_dec_in_dec_end : dec → dec → dec
  | Dec_open_longstrid_dots_longstridn : List longstrid → dec
  | Dec_empty : dec
  | Dec_dec_semi_dec : dec → dec → dec
  | Dec_infix_d_vid_dots_vidn : List String → dec
  | Dec_infixr_d_vid_dots_vidn : List String → dec
  | Dec_nonfix_vid_dots_vidn : List String → dec
inductive valbind : Type
  | Valbind_pat_eq_exp_and_valbind : pat → exp → Option valbind → valbind
  | Valbind_rec_valbind : valbind → valbind
inductive datbind : Type
  | Datbind_tyvarseq_tycon_eq_conbind_and_datbind : List String → String → conbind → Option datbind → datbind
inductive conbind : Type
  | Conbind_vid_of_ty_bar_conbind : String → Option ty → Option conbind → conbind
inductive ty : Type
  | Ty_tyvar : String → ty
  | Ty_lb_tyrow_rb : Option tyrow → ty
  | Ty_tyseq_longtycon : List ty → longtycon → ty
  | Ty_ty_arrow_ty : ty → ty → ty
  | Ty_lp_ty_rp : ty → ty
inductive pat : Type
  | Pat_atpat : atpat → pat
  | Pat_longvid_atpat : longvid → atpat → pat
  | Pat_pat_vid_pat : pat → String → pat → pat
  | Pat_pat_colon_ty : pat → ty → pat
  | Pat_vid_colon_ty_as_pat : String → Option ty → pat → pat
inductive exbind : Type
  | Exbind_vid_of_ty_and_exbind : String → Option ty → Option exbind → exbind
  | Exbind_vid_eq_longvid_and_exbind : String → longvid → Option exbind → exbind
inductive typbind : Type
  | Typbind_tyvarseq_tycon_eq_ty_and_typbind : List String → String → ty → Option typbind → typbind
inductive tyrow : Type
  | Tyrow_lab_colon_ty_comma_tyrow : String → ty → Option tyrow → tyrow
inductive atpat : Type
  | Atpat_wildcard : atpat
  | Atpat_scon : scon → atpat
  | Atpat_longvid : longvid → atpat
  | Atpat_lb_patrow_rb : Option patrow → atpat
  | Atpat_lp_pat_rp : pat → atpat
inductive patrow : Type
  | Patrow_dots : patrow
  | Patrow_lab_eq_pat_comma_patrow : String → pat → Option patrow → patrow
end
abbrev tyvarseq : Type := List String
abbrev tyseq : Type := List ty

-- the constructors under HOL4's names: the one line the backend emits after the datatypes
open tyname semtype typescheme idstatus typefcn env context
open atexp exprow exp match_ mrule dec valbind datbind conbind ty pat exbind typbind tyrow atpat patrow

-- the builtins the prelude leaves uninterpreted (D8): type(scon), exn, ref.  An `axiom` would do for the
-- logic, but the code generator refuses a definition that uses one; `opaque` needs only an Inhabited instance
opaque type_of_scon : scon → semtype
opaque exn : semtype
opaque tyname_ref : tyname

-- 4.3 projection, injection and modification
def T_of_Context : context → List tyname | .Context T_ _ _ => T_
def U_of_Context : context → List String | .Context _ U _ => U
def E_of_Context : context → env | .Context _ _ E => E
def SE_of_Env : env → strenv | .Env SE _ _ => SE
def TE_of_Env : env → tyenv | .Env _ TE _ => TE
def VE_of_Env : env → valenv | .Env _ _ VE => VE
def scheme_of_Type (tau : semtype) : typescheme := TypeScheme_forall [] tau   -- 4.5: tau is forall (). tau
def same_tyname (t t' : tyname) : Bool := stamp t == stamp t'                 -- a name is its stamp

-- lookup: E(strid1.....stridk.vid) = (VE of (SE of ... (SE of E)(strid1) ...)(stridk))(vid); C(x) = (E of C)(x)
def lookup_strpath : env → List String → Option env
  | E, [] => some E
  | E, strid :: path =>
      match lookupMap (SE_of_Env E) strid with
      | none => none
      | some E' => lookup_strpath E' path
def lookup_LongVId_Env (E : env) (lv : longvid) : Option (typescheme × idstatus) :=
  match lookup_strpath E lv.1 with
  | none => none
  | some E' => lookupMap (VE_of_Env E') lv.2
def lookup_LongVId_Context (C_ : context) (lv : longvid) : Option (typescheme × idstatus) :=
  lookup_LongVId_Env (E_of_Context C_) lv
def lookup_VId_Context (C_ : context) (vid : String) : Option (typescheme × idstatus) :=
  lookupMap (VE_of_Env (E_of_Context C_)) vid
def lookup_LongTyCon_Context (C_ : context) (lt : longtycon) : Option tystr :=
  match lookup_strpath (E_of_Context C_) lt.1 with
  | none => none
  | some E' => lookupMap (TE_of_Env E') lt.2

/- 4.4 equality types and substitution: the two operations rule 2's `sigma > tau` needs.
   HOL4 recurses on `Type_rec row` and `Type_con taus t` for the tails; Lean wants a structural (or
   size-decreasing) argument, so the recursion over each nested list is a mutual auxiliary (f_Row, f_Types),
   the `t` of Type_con carried as a parameter. -/
def tyvar_admits_eq (a : String) : Bool := a.take 2 == "''"   -- two primes (2.4)
def eq_tyvar (a : String) : String := if tyvar_admits_eq a then a else "'" ++ a
mutual
def admits_eq_Type : semtype → Bool
  | .Type_tyvar a => tyvar_admits_eq a
  | .Type_rec row => admits_eq_Row row
  | .Type_arrow _ _ => false
  | .Type_con taus t => admits_eq_Types t taus
def admits_eq_Row : List (String × semtype) → Bool
  | [] => true
  | (_, tau) :: row' => admits_eq_Type tau && admits_eq_Row row'
def admits_eq_Types (t : tyname) : List semtype → Bool
  | [] => equality t
  | tau :: taus' => same_tyname t tyname_ref || (admits_eq_Type tau && admits_eq_Types t taus')
end
mutual
def subst_Type (sub : List (String × semtype)) : semtype → semtype   -- tau{tau^(k)/alpha^(k)}
  | .Type_tyvar a => match lookupMap sub a with | none => .Type_tyvar a | some tau' => tau'
  | .Type_rec row => .Type_rec (subst_Row sub row)
  | .Type_arrow tau1 tau2 => .Type_arrow (subst_Type sub tau1) (subst_Type sub tau2)
  | .Type_con taus t => .Type_con (subst_Types sub taus) t
def subst_Row (sub : List (String × semtype)) : List (String × semtype) → List (String × semtype)
  | [] => []
  | (lab, tau) :: row' => (lab, subst_Type sub tau) :: subst_Row sub row'
def subst_Types (sub : List (String × semtype)) : List semtype → List semtype
  | [] => []
  | tau :: taus' => subst_Type sub tau :: subst_Types sub taus'
end

-- 4.5 sigma > tau': a Prop (it quantifies); the boolean operations it uses are lifted with `= true`
def generalises (sigma : typescheme) (tau' : semtype) : Prop :=
  match sigma with
  | .TypeScheme_forall alphas tau =>
      ∃ taus : List semtype, taus.length = alphas.length ∧ tau' = subst_Type (alphas.zip taus) tau ∧
        ∀ au ∈ alphas.zip taus, tyvar_admits_eq au.1 = true → admits_eq_Type au.2 = true

-- the rules
opaque elab_exp : context → exp → semtype → Prop   -- static/exp: no rule chosen in this sample

mutual
inductive elab_atexp : context → atexp → semtype → Prop
  /- rule 1 "special constant"
       C |- scon => type(scon) -/
  | rule_1 : ∀ C_ scon,
      elab_atexp C_ (Atexp_scon scon) (type_of_scon scon)
  /- rule 2 "value identifier"
       C(longvid) = (sigma, is)      sigma > tau
       C |- longvid => tau -/
  | rule_2 : ∀ C_ longvid tau sigma is_,
      lookup_LongVId_Context C_ longvid = some (sigma, is_) →
      generalises sigma tau →
      elab_atexp C_ (Atexp_longvid longvid) tau
  /- rule 3 "record"
       <C |- exprow => rho>
       C |- { <exprow> } => {} <+ rho> in Type -/
  | rule_3 : ∀ C_,
      elab_atexp C_ (Atexp_lb_exprow_rb none) (Type_rec [])
  /- rule 3.1 "record" (the options as instance 1) -/
  | rule_3_1 : ∀ C_ exprow rho,
      elab_exprow C_ exprow rho →
      elab_atexp C_ (Atexp_lb_exprow_rb (some exprow)) (Type_rec (plusMap [] rho))
inductive elab_exprow : context → exprow → rowtype → Prop
  /- rule 6 "expression row"
       C |- exp => tau      <C |- exprow => rho>
       C |- lab = exp <, exprow> => {lab |-> tau} <+ rho> -/
  | rule_6 : ∀ C_ lab exp tau,
      elab_exp C_ exp tau →
      elab_exprow C_ (Exprow_lab_eq_exp_comma_exprow lab exp none) [(lab, tau)]
  /- rule 6.1 "expression row" (the options as instance 1) -/
  | rule_6_1 : ∀ C_ lab exp exprow tau rho,
      elab_exp C_ exp tau →
      elab_exprow C_ exprow rho →
      elab_exprow C_ (Exprow_lab_eq_exp_comma_exprow lab exp (some exprow)) (plusMap [(lab, tau)] rho)
end

-- a derivation, the shape of the replay: {} : {} in the empty context
example : elab_atexp (Context [] [] (Env [] [] [])) (Atexp_lb_exprow_rb none) (Type_rec []) :=
  elab_atexp.rule_3 _

#check @elab_atexp.rec
