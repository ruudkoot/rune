(* vodump FILE...: what compiled libraries of Rocq hold, read by OCaml's own
   Marshal with the types of Rocq's kernel. vodump.sml beside it prints the same
   of what language/rocq reads, and tests/runner/rttrocq.sml compares the two
   texts, byte for byte.

   For each file it prints a line for the library, for each declaration, module
   and proof in it, and for how many terms of each constructor they have, each
   written out as a tree. A declaration's line has its path, and a hash of
   each of its parts: of what is in the part, by its constructors, names and
   numbers, and not of how the file stores or shares it.

   It is compiled against the libraries of the Rocq that wrote the files (its
   kernel, `rocq-runtime.kernel`). A type that the kernel keeps to itself is
   written again below, by its layout. *)
open Names
open Constr
open Declarations
open Mod_declarations

(* ---- Hashes ----

   Two hashes of 31 bits side by side. *)

let low = 0x7FFFFFFF
let add h x =
  let a = ((h land low) * 48271 + (x land low) + 11) mod 2147483647 in
  let b = ((h lsr 31) * 69621 + (x lsr 31) + 3 * (x land low) + 7) mod 2147483629 in
  a lor (b lsl 31)
let node tag parts = List.fold_left add (tag + 1000) parts

(* a number, of any sign, in pieces of 30 bits *)
let bits = 1 lsl 30 - 1
let int n = node 1 [n land bits; (n asr 30) land bits; (n asr 60) land 7]
let bool b = int (if b then 1 else 0)
let str s = String.fold_left (fun h c -> add h (Char.code c)) (add (node 2 []) (String.length s)) s
let array f v = Array.fold_left (fun h x -> add h (f x)) (add (node 3 []) (Array.length v)) v
let list f l = List.fold_left (fun h x -> add h (f x)) (add (node 3 []) (List.length l)) l
let option f = function None -> node 4 [] | Some x -> node 5 [f x]
let pair f g (x, y) = node 6 [f x; g y]
(* A map or a set by its fold, in the order of its tree. *)
let map fold f g m = list (pair f g) (List.rev (fold (fun k x l -> (k, x) :: l) m []))
let set fold f s = list f (List.rev (fold (fun x l -> x :: l) s []))
(* the two halves of 64 bits *)
let int64 w =
  node 7 [Int64.to_int (Int64.shift_right_logical w 32); Int64.to_int (Int64.logand w 0xFFFFFFFFL)]

(* ---- Names ---- *)

let id x = str (Id.to_string x)
let dp d = list id (List.rev (DirPath.repr d))
let bound m = let (i, x, d) = MBId.repr m in node 10 [int i; id x; dp d]
let rec mp = function
  | ModPath.MPfile d -> node 11 [dp d]
  | ModPath.MPbound m -> node 12 [bound m]
  | ModPath.MPdot (p, l) -> node 13 [mp p; id (Label.to_id l)]
let kn k = node 14 [mp (KerName.modpath k); id (Label.to_id (KerName.label k))]
let constant c = node 15 [kn (Constant.user c); kn (Constant.canonical c)]
let mutind m = node 15 [kn (MutInd.user m); kn (MutInd.canonical m)]
let inductive (m, i) = node 16 [mutind m; int i]
let constructor (i, j) = node 17 [inductive i; int j]
let projection p =
  node 18 [inductive (Projection.Repr.inductive p); int (Projection.Repr.npars p); int (Projection.Repr.arg p)]
let name = function Name.Anonymous -> node 4 [] | Name.Name x -> node 5 [id x]

(* ---- Universes ---- *)

let level l =
  if Univ.Level.is_set l then node 20 []
  else
    match Univ.Level.name l, Univ.Level.var_index l with
    | Some g, _ -> let (d, s, i) = Univ.UGlobal.repr g in node 21 [dp d; str s; int i]
    | None, Some i -> node 22 [int i]
    | None, None -> failwith "a level"
let universe u = list (pair level int) (Univ.Universe.repr u)
let qglobal q = let (d, i) = Sorts.QGlobal.repr q in node 23 [dp d; int i]
let qvar q =
  match Sorts.QVar.repr q with
  | Sorts.QVar.Var i -> node 24 [int i]
  | Sorts.QVar.Secvar i -> node 25 [int i]
  | Sorts.QVar.Unif _ -> failwith "a quality"
let quality = function
  | Sorts.Quality.QVar q -> qvar q
  | Sorts.Quality.QConstant Sorts.Quality.QProp -> node 26 []
  | Sorts.Quality.QConstant Sorts.Quality.QSProp -> node 27 []
  | Sorts.Quality.QConstant Sorts.Quality.QType -> node 28 []
  | Sorts.Quality.QGlobal g -> qglobal g
let sort = function
  | Sorts.SProp -> node 30 []
  | Sorts.Prop -> node 31 []
  | Sorts.Set -> node 32 []
  | Sorts.Type u -> node 33 [universe u]
  | Sorts.GSort (g, u) -> node 34 [qglobal g; universe u]
  | Sorts.VSort (q, u) -> node 34 [qvar q; universe u]
let relevance = function
  | Sorts.Relevant -> node 35 []
  | Sorts.Irrelevant -> node 36 []
  | Sorts.RelevanceVar q -> node 37 [qvar q]
let instance u = let (q, l) = UVars.Instance.to_array u in node 38 [array quality q; array level l]

let elim (q, Sorts.ElimConstraint.ElimTo, r) = pair quality quality (q, r)
let elims s = set Sorts.ElimConstraints.fold elim s
let order = function Univ.UnivConstraint.Lt -> 0 | Univ.UnivConstraint.Le -> 1 | Univ.UnivConstraint.Eq -> 2
let constr3 (a, k, b) = node 39 [level a; int (order k); level b]
let constraints s = set Univ.UnivConstraints.fold constr3 s
let auctx c =
  let c = UVars.AbstractContext.repr c in
  let { UVars.quals; univs } = UVars.UContext.names c in
  node 40 [array name quals; array name univs; elims (UVars.UContext.elim_constraints c);
           constraints (UVars.UContext.univ_constraints c)]
let levels (l, c) = node 41 [set Univ.Level.Set.fold level l; constraints c]

(* ---- Terms ---- *)

let constructors =
  [| "Rel"; "Var"; "Meta"; "Evar"; "Sort"; "Cast"; "Prod"; "Lambda"; "LetIn"; "App"; "Const"; "Ind";
     "Construct"; "Case"; "Fix"; "CoFix"; "Proj"; "Int"; "Float"; "String"; "Array" |]
let counts = Array.make 21 0

(* Terms in substitutions and strategies are not counted: the same one is met
   many times. *)
let counting = ref true
let uncounted f x = let old = !counting in counting := false; let h = f x in counting := old; h

let binder { Context.binder_name; binder_relevance } = node 45 [name binder_name; relevance binder_relevance]

let rec term c =
  let is i parts = if !counting then counts.(i) <- counts.(i) + 1; node (50 + i) parts in
  match kind c with
  | Rel i -> is 0 [int i]
  | Var x -> is 1 [id x]
  | Meta _ | Evar _ -> failwith "a term that is not whole"
  | Sort s -> is 4 [sort s]
  | Cast (t, k, ty) -> is 5 [term t; int (match k with VMcast -> 1 | NATIVEcast -> 2 | DEFAULTcast -> 0); term ty]
  | Prod (x, a, b) -> is 6 [binder x; term a; term b]
  | Lambda (x, a, b) -> is 7 [binder x; term a; term b]
  | LetIn (x, v, a, b) -> is 8 [binder x; term v; term a; term b]
  | App (f, v) -> is 9 [term f; array term v]
  | Const (c, u) -> is 10 [constant c; instance u]
  | Ind (i, u) -> is 11 [inductive i; instance u]
  | Construct (c, u) -> is 12 [constructor c; instance u]
  | Case (i, u, ps, (p, r), iv, c, brs) ->
    let scope (xs, t) = pair (array binder) term (xs, t) in
    is 13 [inductive i.ci_ind; int i.ci_npar; array int i.ci_cstr_ndecls; array int i.ci_cstr_nargs;
           instance u; array term ps; scope p; relevance r;
           (match iv with NoInvert -> node 4 [] | CaseInvert { indices } -> node 5 [array term indices]);
           term c; array scope brs]
  | Fix ((rs, i), r) -> is 14 [array int rs; int i; recursive r]
  | CoFix (i, r) -> is 15 [int i; recursive r]
  | Proj (p, r, t) ->
    is 16 [projection (Projection.repr p); bool (Projection.unfolded p); relevance r; term t]
  | Int i -> is 17 [int64 (Uint63.to_int64 i)]
  | Float f ->
    (* every NaN is one to the kernel *)
    let f = Float64.to_float f in
    is 18 [int64 (if f <> f then 0x7FF8000000000000L else Int64.bits_of_float f)]
  | String s -> is 19 [str (Pstring.to_string s)]
  | Array (u, v, d, ty) -> is 20 [instance u; array term v; term d; term ty]
and recursive (xs, ts, bs) = node 46 [array binder xs; array term ts; array term bs]

(* ---- Contexts ---- *)

let rel_context c =
  list (function
      | Context.Rel.Declaration.LocalAssum (x, t) -> node 47 [binder x; term t]
      | Context.Rel.Declaration.LocalDef (x, v, t) -> node 48 [binder x; term v; term t])
    (List.rev c)
let named_context c =
  let var { Context.binder_name; binder_relevance } = node 45 [id binder_name; relevance binder_relevance] in
  list (function
      | Context.Named.Declaration.LocalAssum (x, t) -> node 47 [var x; term t]
      | Context.Named.Declaration.LocalDef (x, v, t) -> node 48 [var x; term v; term t])
    (List.rev c)
let universes = function Monomorphic -> node 4 [] | Polymorphic c -> node 5 [auctx c]

(* ---- Substitutions ---- *)

type hint = Inline of int * (constr * UVars.AbstractContext.t) option | Equiv of KerName.t
type resolver = { root : ModPath.t; paths : ModPath.t ModPath.Map.t; names : hint KerName.Map.t }

(* The last few that were hashed: one is in many constants, and may be large. *)
let once f =
  let last = ref [] in
  fun x ->
    match List.assq_opt x !last with
    | Some h -> h
    | None ->
      let h = uncounted f x in
      last := (x, h) :: List.filteri (fun i _ -> i < 30) !last; h

let resolver = once (fun r ->
    let hint = function
      | Inline (i, c) -> node 70 [int i; option (pair term auctx) c]
      | Equiv k -> node 71 [kn k] in
    node 72 [mp r.root; map ModPath.Map.fold mp mp r.paths;
             map KerName.Map.fold kn hint r.names])
let delta (r : Mod_subst.delta_resolver) = resolver (Obj.magic r)
let substitution = once (fun s -> map ModPath.Map.fold mp resolver s)

type reuse = { arguments : Id.t list; reused : UVars.Instance.t }
type discharge = { uses : reuse Cmap_env.t * reuse Mindmap_env.t; over : over }
and over = { context : named_context; bound : UVars.AbstractContext.t; was : UVars.Instance.t }
let discharge = once (fun d ->
    let reuse r = pair (list id) instance (r.arguments, r.reused) in
    node 73 [map Cmap_env.fold constant reuse (fst d.uses);
             map Mindmap_env.fold mutind reuse (snd d.uses);
             named_context d.over.context; auctx d.over.bound; instance d.over.was])

(* ---- Flags ---- *)

type strategies =
  { variables : Conv_oracle.level Id.Map.t; constants : Conv_oracle.level Cmap.t;
    projections : Conv_oracle.level PRmap.t; tr_variables : Id.Pred.t; tr_constants : Cpred.t;
    tr_projections : PRpred.t }
let strategies = once (fun s ->
    let strategy = function
      | Conv_oracle.Expand -> node 75 [] | Conv_oracle.Level i -> node 76 [int i] | Conv_oracle.Opaque -> node 77 [] in
    let choice f = pair bool (list f) in
    node 78 [map Id.Map.fold id strategy s.variables;
             map Cmap.fold constant strategy s.constants;
             map PRmap.fold projection strategy s.projections;
             choice id (Id.Pred.elements s.tr_variables); choice constant (Cpred.elements s.tr_constants);
             choice projection (PRpred.elements s.tr_projections)])
let flags f =
  node 79 (strategies (Obj.magic f.conv_oracle)
           :: List.map bool [f.check_guarded; f.check_positive; f.check_universes; f.check_eliminations;
                             f.share_reduction; f.unfold_dep_heuristic; f.enable_VM; f.enable_native_compiler;
                             f.indices_matter; f.impredicative_set; f.sprop_allowed; f.allow_uip])

(* ---- Declarations ---- *)

let line parts hashes =
  print_string (String.concat "\t" parts);
  List.iter (fun h -> Printf.printf "\t%x" h) hashes;
  print_newline ()

let inline = option int
let constant_line path cb =
  let body = match cb.const_body with
    | Undef i -> node 80 [inline i]
    | Def t -> node 81 [term t]
    | OpaqueDef o ->
      let (subst, sections, d, i) = Opaqueproof.repr o in
      node 82 [list substitution (Obj.magic subst); list discharge (Obj.magic sections); dp d;
               int (Opaqueproof.repr_handle i)]
    | Primitive p -> node 83 [int (Obj.magic p)]
    | Symbol _ -> failwith "a symbol" in
  line ["constant"; path]
    [body; named_context cb.const_hyps; instance cb.const_univ_hyps; term cb.const_type;
     relevance cb.const_relevance; universes cb.const_universes; bool cb.const_inline_code;
     flags cb.const_typing_flags]

(* Of an automaton: where it begins, and of each state what it is and where its
   arguments go. *)
type automaton = { start : int; states : (recarg * int array array) array }
let automaton a =
  let recursive = function
    | Norec -> node 85 [] | Mrec (RecArgInd i) -> node 86 [inductive i] | Mrec (RecArgPrim c) -> node 87 [constant c] in
  pair int (array (pair recursive (array (array int)))) (a.start, a.states)

let inductive_line path p =
  let record = match p.mind_record with
    | NotRecord -> node 88 []
    | FakeRecord -> node 89 []
    | PrimRecord { id = x; projections; relevances; tys; has_eta } ->
      node 90 [id x; array id projections; array relevance relevances; array term tys;
               int (match has_eta with AlwaysEta -> 0 | MaybeEta -> 1 | NoEta -> 2)] in
  let squash = function
    | AlwaysSquashed -> node 91 [] | SometimesSquashed s -> node 92 [set Sorts.Quality.Set.fold quality s] in
  line ["type"; path ^ "." ^ Id.to_string p.mind_typename]
    [rel_context p.mind_arity_ctxt; sort p.mind_sort; term p.mind_user_arity; record; array id p.mind_consnames;
     array term p.mind_user_lc; int p.mind_nrealargs; int p.mind_nrealdecls; option squash p.mind_squashed;
     array (pair rel_context term) p.mind_nf_lc; array int p.mind_consnrealargs; array int p.mind_consnrealdecls;
     automaton (Obj.magic p.mind_automaton); relevance p.mind_relevance; bool p.mind_relies_on_indices_not_mattering]

let block_line path b =
  let template t =
    node 93 [list (option sort) t.template_param_arguments; sort t.template_concl; auctx t.template_context;
             instance t.template_defaults] in
  let variance = array (fun v -> int (match v with
      | UVars.Variance.Irrelevant -> 0 | UVars.Variance.Covariant -> 1 | UVars.Variance.Invariant -> 2)) in
  line ["block"; path]
    [int (Array.length b.mind_packets); int (match b.mind_finite with Finite -> 0 | CoFinite -> 1 | BiFinite -> 2);
     named_context b.mind_hyps; instance b.mind_univ_hyps; int b.mind_nparams; int b.mind_nparams_rec;
     rel_context b.mind_params_ctxt; universes b.mind_universes; option template b.mind_template;
     option variance b.mind_variance; option variance b.mind_sec_variance; option bool b.mind_private;
     flags b.mind_typing_flags];
  Array.iter (inductive_line path) b.mind_packets

(* ---- Modules ---- *)

let rec expression = function
  | MEident p -> node 95 [mp p]
  | MEapply (e, p) -> node 96 [expression e; mp p]
  | MEwith (e, WithMod (xs, p)) -> node 97 [expression e; list id xs; mp p]
  | MEwith (e, WithDef (xs, (c, u))) -> node 98 [expression e; list id xs; term c; option auctx u]
let functor_expression e =
  let rec go n = function MENoFunctor e -> node 99 [int n; expression e] | MEMoreFunctor e -> go (n + 1) e in
  go 0 e

let rec field path (l, f) =
  let path = path ^ "." ^ Label.to_string l in
  match f with
  | SFBconst c -> constant_line path c
  | SFBmind b -> block_line path b
  | SFBrules _ -> failwith "rewrite rules"
  | SFBmodule m -> module_lines path m
  | SFBmodtype t -> type_lines path t
and signature path = function
  | NoFunctor s -> List.iter (field path) s
  | MoreFunctor (x, t, s) ->
    line ["functor"; path] [bound x];
    type_lines (path ^ "(" ^ Id.to_string (let (_, x, _) = MBId.repr x in x) ^ ")") t;
    signature path s
and module_lines path m =
  let made = match mod_expr m with
    | Abstract -> node 100 [] | FullStruct -> node 101 [] | Algebraic e -> node 102 [functor_expression e]
    | Struct (r, _) -> node 103 [delta r] in
  line ["module"; path] [made; option functor_expression (mod_type_alg m); delta (mod_delta m)];
  (match mod_expr m with Struct (_, s) -> List.iter (field (path ^ "{}")) s | _ -> ());
  signature path (mod_type m)
and type_lines path t =
  line ["module type"; path] [option functor_expression (mod_type_alg t); delta (mod_delta t)];
  signature path (mod_type t)

(* ---- Files ---- *)

type compiled =
  { comp_name : DirPath.t; comp_mod : module_body; comp_univs : Univ.ContextSet.t;
    comp_sorts : Sorts.QGlobal.Set.t * Sorts.ElimConstraints.t; comp_deps : (DirPath.t * digest) array;
    comp_flags : permanent; comp_retro : Retroknowledge.action list }
and digest = Digest of string
and permanent = { rewrite_rules : bool }
type library = { md_compiled : compiled; md_syntax : Obj.t; md_objects : Obj.t }
type summary = { md_name : DirPath.t; md_deps : (DirPath.t * digest) array; md_ocaml : string; md_info : Obj.t }

let requires = array (pair dp (fun (Digest d) -> str d))
let built_in = function
  | Retroknowledge.Register_ind (p, i) ->
    let n : int = match p with
      | CPrimitives.PIT_bool -> 0 | CPrimitives.PIT_carry -> 1 | CPrimitives.PIT_pair -> 2
      | CPrimitives.PIT_cmp -> 3 | CPrimitives.PIT_f_cmp -> 4 | CPrimitives.PIT_f_class -> 5 in
    node 110 [int n; inductive i]
  | Retroknowledge.Register_type (p, c) ->
    let n : int = match p with
      | CPrimitives.PT_int63 -> 0 | CPrimitives.PT_float64 -> 1 | CPrimitives.PT_string -> 2
      | CPrimitives.PT_array -> 3 in
    node 111 [int n; constant c]

let file f =
  let ch = ObjFile.open_in ~file:f in
  let segment name = fst (ObjFile.marshal_in_segment ch ~segment:(ObjFile.make_id name)) in
  let (s : summary) = segment "summary" in
  let (l : library) = segment "library" in
  let (proofs : Opaqueproof.opaque_proofterm option array) = segment "opaques" in
  ObjFile.close_in ch;
  Array.fill counts 0 21 0;
  let c = l.md_compiled in
  let name = DirPath.to_string c.comp_name in
  line ["library"; name]
    [dp s.md_name; requires s.md_deps; requires c.comp_deps; levels c.comp_univs;
     set Sorts.QGlobal.Set.fold qglobal (fst c.comp_sorts); elims (snd c.comp_sorts);
     bool c.comp_flags.rewrite_rules; list built_in c.comp_retro];
  module_lines name c.comp_mod;
  Array.iteri (fun i p ->
      match p with
      | None -> line ["proof"; string_of_int i; "none"] []
      | Some (t, u) ->
        line ["proof"; string_of_int i]
          [term t; (match u with Opaqueproof.PrivateMonomorphic () -> node 4 []
                               | Opaqueproof.PrivatePolymorphic u -> node 5 [levels u])]) proofs;
  Array.iteri (fun i n -> Printf.printf "%s\t%d\n" constructors.(i) n) counts

let () = for i = 1 to Array.length Sys.argv - 1 do file Sys.argv.(i) done
