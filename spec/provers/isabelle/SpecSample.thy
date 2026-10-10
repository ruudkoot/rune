(* SpecSample.thy -- the hand translation target of the Isabelle/HOL backend (docs/plans/specification.md,
   D8, M9): the object datatypes and the grammar of spec/generated/hol/SpecObjScript.sml, the operations
   rules 1-3 reach, and rules 1, 2, 3 (with 3.1, its option instance) of SpecRulesScript.sml, translated by
   hand into Isabelle's idiom; rule 6 (with 6.1) is included so that the inductive block is mutual, as the
   whole export is.
   What this fixes for the backend (spec/provers/README.md records the decisions):
     the datatypes      datatype, nested through list/prod/option, the grammar as one `and` block;
     a builtin          consts (uninterpreted, as HOL4's new_constant);
     a judgement whose rules are not chosen   consts, of type ... => bool;
     a map lookup premise   lookupMap ... = Some (...);
     a side condition   the operation applied, bool as in HOL4;
     the rules          one `inductive ... and ... where` block, the free variables generalised by Isabelle
                        as HOL4 does, the premises in ⟦ ... ⟧ ⟹.
   Check: isabelle build -D spec/provers/isabelle   (the ROOT beside this file; the HOL image must exist) *)
theory SpecSample
  imports SpecPrelude
begin

section \<open>the identifier classes (2.4)\<close>

type_synonym scon = "string \<times> string"
type_synonym longvid = "string list \<times> string"
type_synonym lab = string
type_synonym tycon = string
type_synonym tyvar = string
type_synonym vid = string
type_synonym longtycon = "string list \<times> string"
type_synonym longstrid = "string list \<times> string"
type_synonym strid = string

section \<open>the semantic objects\<close>

text \<open>TyName t with arity : nat, equality : bool\<close>
datatype tyname = TyName atom nat bool
fun stamp :: "tyname \<Rightarrow> atom" where "stamp (TyName s a0 a1) = s"
fun arity :: "tyname \<Rightarrow> nat" where "arity (TyName s a0 a1) = a0"
fun equality :: "tyname \<Rightarrow> bool" where "equality (TyName s a0 a1) = a1"

text \<open>Type tau ::= alpha "type variable"\<close>
datatype semtype =
    Type_tyvar string
  | Type_rec "(string \<times> semtype) list"
  | Type_arrow semtype semtype
  | Type_con "semtype list" tyname

text \<open>TypeScheme sigma ::= forall alpha^(k). tau\<close>
datatype typescheme = TypeScheme_forall "string list" semtype

text \<open>IdStatus is ::= #c | #e | #v\<close>
datatype idstatus = IdStatus_c | IdStatus_e | IdStatus_v

text \<open>TypeFcn theta ::= Lambda alpha^(k). tau\<close>
datatype typefcn = TypeFcn_Lambda "string list" semtype

text \<open>Env E = SE, TE, VE\<close>
datatype env = Env "(string \<times> env) list"
                   "(string \<times> (typefcn \<times> (string \<times> (typescheme \<times> idstatus)) list)) list"
                   "(string \<times> (typescheme \<times> idstatus)) list"

text \<open>Context C = T, U, E; `context` is an Isabelle keyword, so the type is context_\<close>
datatype context_ = Context "tyname list" "string list" env

type_synonym rowtype = "(string \<times> semtype) list"
type_synonym valenv = "(string \<times> (typescheme \<times> idstatus)) list"
type_synonym tyenv = "(string \<times> (typefcn \<times> (string \<times> (typescheme \<times> idstatus)) list)) list"
type_synonym tyvarset = "string list"
type_synonym tynameset = "tyname list"
type_synonym strenv = "(string \<times> env) list"
type_synonym tystr = "typefcn \<times> (string \<times> (typescheme \<times> idstatus)) list"

section \<open>the grammar (2.8, Figures 3 and 4): one mutual block; the class match is match_ (a keyword in Rocq and Lean)\<close>

datatype atexp =
    Atexp_scon scon
  | Atexp_longvid longvid
  | Atexp_lb_exprow_rb "exprow option"
  | Atexp_let_dec_in_exp_end dec exp
  | Atexp_lp_exp_rp exp
and exprow =
    Exprow_lab_eq_exp_comma_exprow string exp "exprow option"
and exp =
    Exp_atexp atexp
  | Exp_exp_atexp exp atexp
  | Exp_exp_vid_exp exp string exp
  | Exp_exp_colon_ty exp ty
  | Exp_exp_handle_match exp match_
  | Exp_raise_exp exp
  | Exp_fn_match match_
and match_ =
    Match_mrule_bar_match mrule "match_ option"
and mrule =
    Mrule_pat_darrow_exp pat exp
and dec =
    Dec_val_tyvarseq_valbind "string list" valbind
  | Dec_type_typbind typbind
  | Dec_datatype_datbind datbind
  | Dec_datatype_tycon_eq_datatype_longtycon string longtycon
  | Dec_abstype_datbind_with_dec_end datbind dec
  | Dec_exception_exbind exbind
  | Dec_local_dec_in_dec_end dec dec
  | Dec_open_longstrid_dots_longstridn "longstrid list"
  | Dec_empty
  | Dec_dec_semi_dec dec dec
  | Dec_infix_d_vid_dots_vidn "string list"
  | Dec_infixr_d_vid_dots_vidn "string list"
  | Dec_nonfix_vid_dots_vidn "string list"
and valbind =
    Valbind_pat_eq_exp_and_valbind pat exp "valbind option"
  | Valbind_rec_valbind valbind
and datbind =
    Datbind_tyvarseq_tycon_eq_conbind_and_datbind "string list" string conbind "datbind option"
and conbind =
    Conbind_vid_of_ty_bar_conbind string "ty option" "conbind option"
and ty =
    Ty_tyvar string
  | Ty_lb_tyrow_rb "tyrow option"
  | Ty_tyseq_longtycon "ty list" longtycon
  | Ty_ty_arrow_ty ty ty
  | Ty_lp_ty_rp ty
and pat =
    Pat_atpat atpat
  | Pat_longvid_atpat longvid atpat
  | Pat_pat_vid_pat pat string pat
  | Pat_pat_colon_ty pat ty
  | Pat_vid_colon_ty_as_pat string "ty option" pat
and exbind =
    Exbind_vid_of_ty_and_exbind string "ty option" "exbind option"
  | Exbind_vid_eq_longvid_and_exbind string longvid "exbind option"
and typbind =
    Typbind_tyvarseq_tycon_eq_ty_and_typbind "string list" string ty "typbind option"
and tyrow =
    Tyrow_lab_colon_ty_comma_tyrow string ty "tyrow option"
and atpat =
    Atpat_wildcard
  | Atpat_scon scon
  | Atpat_longvid longvid
  | Atpat_lb_patrow_rb "patrow option"
  | Atpat_lp_pat_rp pat
and patrow =
    Patrow_dots
  | Patrow_lab_eq_pat_comma_patrow string pat "patrow option"
type_synonym tyvarseq = "string list"
type_synonym tyseq = "ty list"

section \<open>the builtins the prelude leaves uninterpreted (D8): type(scon), exn, ref\<close>

consts type_of_scon :: "scon \<Rightarrow> semtype"
consts exn :: semtype
consts tyname_ref :: tyname

section \<open>4.3 projection, injection and modification\<close>

fun T_of_Context :: "context_ \<Rightarrow> tyname list" where "T_of_Context (Context T_ U E) = T_"
fun U_of_Context :: "context_ \<Rightarrow> string list" where "U_of_Context (Context T_ U E) = U"
fun E_of_Context :: "context_ \<Rightarrow> env" where "E_of_Context (Context T_ U E) = E"
fun SE_of_Env :: "env \<Rightarrow> strenv" where "SE_of_Env (Env SE TE VE) = SE"
fun TE_of_Env :: "env \<Rightarrow> tyenv" where "TE_of_Env (Env SE TE VE) = TE"
fun VE_of_Env :: "env \<Rightarrow> valenv" where "VE_of_Env (Env SE TE VE) = VE"
definition scheme_of_Type :: "semtype \<Rightarrow> typescheme" where
  "scheme_of_Type tau = TypeScheme_forall [] tau"                  \<comment> \<open>4.5: tau is forall (). tau\<close>
definition same_tyname :: "tyname \<Rightarrow> tyname \<Rightarrow> bool" where
  "same_tyname t t' \<longleftrightarrow> stamp t = stamp t'"                       \<comment> \<open>a name is its stamp\<close>

text \<open>lookup: E(strid1.....stridk.vid) = (VE of (SE of ... (SE of E)(strid1) ...)(stridk))(vid); C(x) = (E of C)(x)\<close>
fun lookup_strpath :: "env \<Rightarrow> string list \<Rightarrow> env option" where
  "lookup_strpath E [] = Some E"
| "lookup_strpath E (strid # path) =
     (case lookupMap (SE_of_Env E) strid of None \<Rightarrow> None | Some E' \<Rightarrow> lookup_strpath E' path)"
definition lookup_LongVId_Env :: "env \<Rightarrow> longvid \<Rightarrow> (typescheme \<times> idstatus) option" where
  "lookup_LongVId_Env E lv =
     (case lookup_strpath E (fst lv) of None \<Rightarrow> None | Some E' \<Rightarrow> lookupMap (VE_of_Env E') (snd lv))"
definition lookup_LongVId_Context :: "context_ \<Rightarrow> longvid \<Rightarrow> (typescheme \<times> idstatus) option" where
  "lookup_LongVId_Context C_ lv = lookup_LongVId_Env (E_of_Context C_) lv"
definition lookup_VId_Context :: "context_ \<Rightarrow> string \<Rightarrow> (typescheme \<times> idstatus) option" where
  "lookup_VId_Context C_ vid = lookupMap (VE_of_Env (E_of_Context C_)) vid"
definition lookup_LongTyCon_Context :: "context_ \<Rightarrow> longtycon \<Rightarrow> tystr option" where
  "lookup_LongTyCon_Context C_ lt =
     (case lookup_strpath (E_of_Context C_) (fst lt) of None \<Rightarrow> None | Some E' \<Rightarrow> lookupMap (TE_of_Env E') (snd lt))"

section \<open>4.4 equality types and substitution: the two operations rule 2's `sigma > tau` needs\<close>

text \<open>HOL4's shape, recursing on `Type_rec row` and `Type_con taus t` for the tails: `fun` proves
  termination by the datatype's size, as HOL4's Definition does.  A string literal cannot hold a prime,
  so the two primes of 2.4 are CHR 0x27.\<close>
definition tyvar_admits_eq :: "string \<Rightarrow> bool" where
  "tyvar_admits_eq a \<longleftrightarrow> take 2 a = [CHR 0x27, CHR 0x27]"
definition eq_tyvar :: "string \<Rightarrow> string" where
  "eq_tyvar a = (if tyvar_admits_eq a then a else CHR 0x27 # a)"
fun admits_eq_Type :: "semtype \<Rightarrow> bool" where
  "admits_eq_Type (Type_tyvar a) = tyvar_admits_eq a"
| "admits_eq_Type (Type_rec []) = True"
| "admits_eq_Type (Type_rec ((lab, tau) # row)) = (admits_eq_Type tau \<and> admits_eq_Type (Type_rec row))"
| "admits_eq_Type (Type_arrow tau tau') = False"
| "admits_eq_Type (Type_con [] t) = equality t"
| "admits_eq_Type (Type_con (tau # taus) t) =
     (same_tyname t tyname_ref \<or> (admits_eq_Type tau \<and> admits_eq_Type (Type_con taus t)))"
fun subst_Type :: "(string \<times> semtype) list \<Rightarrow> semtype \<Rightarrow> semtype" where   \<comment> \<open>tau{tau^(k)/alpha^(k)}\<close>
  "subst_Type sub (Type_tyvar a) = (case lookupMap sub a of None \<Rightarrow> Type_tyvar a | Some tau \<Rightarrow> tau)"
| "subst_Type sub (Type_rec []) = Type_rec []"
| "subst_Type sub (Type_rec ((lab, tau) # row)) =
     (case subst_Type sub (Type_rec row) of Type_rec row' \<Rightarrow> Type_rec ((lab, subst_Type sub tau) # row') | other \<Rightarrow> other)"
| "subst_Type sub (Type_arrow tau tau') = Type_arrow (subst_Type sub tau) (subst_Type sub tau')"
| "subst_Type sub (Type_con [] t) = Type_con [] t"
| "subst_Type sub (Type_con (tau # taus) t) =
     (case subst_Type sub (Type_con taus t) of Type_con taus' t' \<Rightarrow> Type_con (subst_Type sub tau # taus') t' | other \<Rightarrow> other)"

section \<open>4.5 sigma > tau'\<close>

definition generalises :: "typescheme \<Rightarrow> semtype \<Rightarrow> bool" where
  "generalises sigma tau' \<longleftrightarrow> (case sigma of TypeScheme_forall alphas tau \<Rightarrow>
     (\<exists>taus. length taus = length alphas \<and> tau' = subst_Type (zip alphas taus) tau \<and>
             (\<forall>(a, u) \<in> set (zip alphas taus). tyvar_admits_eq a \<longrightarrow> admits_eq_Type u)))"

section \<open>the rules\<close>

consts elab_exp :: "context_ \<Rightarrow> exp \<Rightarrow> semtype \<Rightarrow> bool"   \<comment> \<open>static/exp: no rule chosen in this sample\<close>

inductive elab_atexp :: "context_ \<Rightarrow> atexp \<Rightarrow> semtype \<Rightarrow> bool"
  and elab_exprow :: "context_ \<Rightarrow> exprow \<Rightarrow> rowtype \<Rightarrow> bool" where
  \<comment> \<open>rule 1 "special constant":  C |- scon => type(scon)\<close>
  rule_1: "elab_atexp C_ (Atexp_scon scon) (type_of_scon scon)"
  \<comment> \<open>rule 2 "value identifier":  C(longvid) = (sigma, is)      sigma > tau  /  C |- longvid => tau\<close>
| rule_2: "\<lbrakk> lookup_LongVId_Context C_ longvid = Some (sigma, is_); generalises sigma tau \<rbrakk> \<Longrightarrow>
           elab_atexp C_ (Atexp_longvid longvid) tau"
  \<comment> \<open>rule 3 "record":  <C |- exprow => rho>  /  C |- { <exprow> } => {} <+ rho> in Type\<close>
| rule_3: "elab_atexp C_ (Atexp_lb_exprow_rb None) (Type_rec [])"
  \<comment> \<open>rule 3.1 "record" (the options as instance 1)\<close>
| rule_3_1: "elab_exprow C_ exprow rho \<Longrightarrow>
             elab_atexp C_ (Atexp_lb_exprow_rb (Some exprow)) (Type_rec (plusMap [] rho))"
  \<comment> \<open>rule 6 "expression row":  C |- exp => tau      <C |- exprow => rho>  /  C |- lab = exp <, exprow> => {lab |-> tau} <+ rho>\<close>
| rule_6: "elab_exp C_ exp tau \<Longrightarrow>
           elab_exprow C_ (Exprow_lab_eq_exp_comma_exprow lab exp None) [(lab, tau)]"
  \<comment> \<open>rule 6.1 "expression row" (the options as instance 1)\<close>
| rule_6_1: "\<lbrakk> elab_exp C_ exp tau; elab_exprow C_ exprow rho \<rbrakk> \<Longrightarrow>
             elab_exprow C_ (Exprow_lab_eq_exp_comma_exprow lab exp (Some exprow)) (plusMap [(lab, tau)] rho)"

text \<open>a derivation, the shape of the replay: {} : {} in the empty context\<close>
lemma derivation_rule_3: "elab_atexp (Context [] [] (Env [] [] [])) (Atexp_lb_exprow_rb None) (Type_rec [])"
  by (rule rule_3)

end
