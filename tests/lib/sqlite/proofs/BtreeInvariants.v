(* BtreeInvariants.v: Machine-checked Rocq 9.3.0 formalization of a B+-tree
   of order (2, 4) (non-root key counts in [2..4], root internal in [1..4],
   root leaf in [0..4]), proving:
   - Structural invariants: key-sortedness, uniform leaf depth, separator
     bounds, and node capacity bounds;
   - Lookup correctness against finite-map semantics to_map;
   - Insert (with leaf/internal node split and root height growth) preserving
     all invariants and satisfying to_map (insert k v t) = update k v (to_map t);
   - Delete (with left/right sibling borrow, sibling merge, and root collapse)
     preserving all invariants and satisfying to_map (delete k t) = remove k (to_map t).

   Zero Axioms, Zero Parameters, Zero Hypotheses, Zero Admitted. *)

From Stdlib Require Import ZArith List Bool Lia PeanoNat.
Import ListNotations.

Open Scope Z_scope.

Definition min_keys : nat := 2%nat.
Definition max_keys : nat := 4%nat.

(* Finite map abstraction over Z keys. *)
Definition fmap (V : Type) : Type := Z -> option V.

Definition map_eq {V : Type} (m1 m2 : fmap V) : Prop :=
  forall k : Z, m1 k = m2 k.

Definition map_update {V : Type} (k : Z) (v : V) (m : fmap V) : fmap V :=
  fun x => if Z.eqb x k then Some v else m x.

Definition map_remove {V : Type} (k : Z) (m : fmap V) : fmap V :=
  fun x => if Z.eqb x k then None else m x.

(* Key interval bounds: lo = Some a means a <= k; hi = Some b means k < b. *)
Definition in_lo (lo : option Z) (k : Z) : Prop :=
  match lo with
  | None => True
  | Some a => a <= k
  end.

Definition in_hi (hi : option Z) (k : Z) : Prop :=
  match hi with
  | None => True
  | Some b => k < b
  end.

Definition in_bounds (lo hi : option Z) (k : Z) : Prop :=
  in_lo lo k /\ in_hi hi k.

Lemma in_bounds_weaken : forall lo hi lo' hi' k,
  (match lo, lo' with None, _ => True | Some a, Some a' => a <= a' | Some _, None => False end) ->
  (match hi, hi' with None, _ => True | Some b, Some b' => b' <= b | Some _, None => False end) ->
  in_bounds lo' hi' k -> in_bounds lo hi k.
Proof.
  intros lo hi lo' hi' k Hlo Hhi [H1 H2].
  split.
  - destruct lo, lo'; simpl in *; try contradiction; try exact I; lia.
  - destruct hi, hi'; simpl in *; try contradiction; try exact I; lia.
Qed.

(* Association list helpers. *)
Fixpoint list_lookup {V : Type} (k : Z) (kvs : list (Z * V)) : option V :=
  match kvs with
  | [] => None
  | (k0, v0) :: rest =>
      if Z.eqb k k0 then Some v0 else list_lookup k rest
  end.

Fixpoint list_insert {V : Type} (k : Z) (v : V) (kvs : list (Z * V)) : list (Z * V) :=
  match kvs with
  | [] => [(k, v)]
  | (k0, v0) :: rest =>
      if Z.ltb k k0 then (k, v) :: (k0, v0) :: rest
      else if Z.eqb k k0 then (k, v) :: rest
      else (k0, v0) :: list_insert k v rest
  end.

Fixpoint list_delete {V : Type} (k : Z) (kvs : list (Z * V)) : list (Z * V) :=
  match kvs with
  | [] => []
  | (k0, v0) :: rest =>
      if Z.eqb k k0 then rest
      else if Z.ltb k k0 then (k0, v0) :: rest
      else (k0, v0) :: list_delete k rest
  end.

(* Strict sortedness + interval bounds on association lists. *)
Fixpoint sorted_kvs {V : Type} (lo hi : option Z) (kvs : list (Z * V)) : Prop :=
  match kvs with
  | [] => True
  | (k, _) :: rest => in_bounds lo hi k /\ sorted_kvs (Some (k + 1)) hi rest
  end.

Lemma sorted_kvs_cons_lt : forall {V : Type} lo hi k (v : V) rest,
  sorted_kvs lo hi ((k, v) :: rest) ->
  forall k', In k' (map fst rest) -> k < k'.
Proof.
  intros V lo hi k v rest H k' Hin.
  simpl in H. destruct H as [_ Hrest].
  clear lo v. revert k Hrest.
  induction rest as [|[k0 v0] tl IH]; intros k Hrest; simpl in *.
  - contradiction.
  - destruct Hrest as [[Hlo _] Htl]. simpl in Hlo.
    destruct Hin as [Heq | Hin].
    + subst k'. lia.
    + specialize (IH Hin k0 Htl). lia.
Qed.

Lemma sorted_kvs_all_bounds : forall {V : Type} lo hi (kvs : list (Z * V)),
  sorted_kvs lo hi kvs ->
  forall k v, In (k, v) kvs -> in_bounds lo hi k.
Proof.
  intros V lo hi kvs. revert lo.
  induction kvs as [|[k0 v0] tl IH]; intros lo H k v Hin; simpl in *.
  - contradiction.
  - destruct H as [Hb0 Htl].
    destruct Hin as [Heq | Hin].
    + injection Heq as Hk Hv. subst k0 v0. exact Hb0.
    + eapply in_bounds_weaken; [| | apply (IH (Some (k0 + 1)) Htl k v Hin)].
      * destruct lo; destruct Hb0 as [Hlo _]; simpl in *; auto; lia.
      * destruct hi; simpl in *; auto; lia.
Qed.

Lemma sorted_kvs_weaken_lo : forall {V : Type} lo lo' hi (kvs : list (Z * V)),
  (match lo, lo' with None, _ => True | Some a, Some a' => a <= a' | Some _, None => False end) ->
  sorted_kvs lo' hi kvs -> sorted_kvs lo hi kvs.
Proof.
  intros V lo lo' hi [|[k0 v0] tl] Hle H; simpl in *; auto.
  destruct H as [[H1 H2] Htl]. split; [split; auto | exact Htl].
  destruct lo, lo'; simpl in *; try contradiction; try exact I; lia.
Qed.

Lemma sorted_kvs_weaken_hi : forall {V : Type} lo hi hi' (kvs : list (Z * V)),
  (match hi, hi' with None, _ => True | Some b, Some b' => b' <= b | Some _, None => False end) ->
  sorted_kvs lo hi' kvs -> sorted_kvs lo hi kvs.
Proof.
  intros V lo hi hi' kvs. revert lo.
  induction kvs as [|[k0 v0] tl IH]; intros lo Hle H; simpl in *; auto.
  destruct H as [[H1 H2] Htl]. split.
  - split; auto. destruct hi, hi'; simpl in *; try contradiction; try exact I; lia.
  - eapply IH; eauto.
Qed.

Lemma list_lookup_app : forall {V : Type} k (l1 l2 : list (Z * V)),
  list_lookup k (l1 ++ l2) =
  match list_lookup k l1 with
  | Some v => Some v
  | None => list_lookup k l2
  end.
Proof.
  intros V k l1 l2. induction l1 as [|[k0 v0] tl IH]; simpl; auto.
  destruct (Z.eqb k k0); auto.
Qed.

Lemma sorted_kvs_lookup_none_out_hi : forall {V : Type} lo (kvs : list (Z * V)) k b,
  sorted_kvs lo (Some b) kvs -> b <= k -> list_lookup k kvs = None.
Proof.
  intros V lo kvs. revert lo.
  induction kvs as [|[k0 v0] tl IH]; intros lo k b H Hbk; simpl in *; auto.
  destruct H as [Hb0 Htl]. destruct Hb0 as [_ Hk0]. simpl in Hk0.
  destruct (Z.eqb k k0) eqn:E.
  - apply Z.eqb_eq in E. lia.
  - eapply IH; eauto.
Qed.

Lemma sorted_kvs_lookup_none_out_lo : forall {V : Type} a hi (kvs : list (Z * V)) k,
  sorted_kvs (Some a) hi kvs -> k < a -> list_lookup k kvs = None.
Proof.
  intros V a hi kvs. revert a.
  induction kvs as [|[k0 v0] tl IH]; intros a k H Hka; simpl in *; auto.
  destruct H as [[Hk0 _] Htl]. simpl in Hk0.
  destruct (Z.eqb k k0) eqn:E.
  - apply Z.eqb_eq in E. lia.
  - eapply IH; [exact Htl | lia].
Qed.

Lemma list_insert_sorted : forall {V : Type} lo hi k (v : V) kvs,
  in_bounds lo hi k ->
  sorted_kvs lo hi kvs ->
  sorted_kvs lo hi (list_insert k v kvs).
Proof.
  intros V lo hi k v kvs. revert lo.
  induction kvs as [|[k0 v0] tl IH]; intros lo Hk Hs; simpl in *.
  - split; [exact Hk | exact I].
  - destruct Hs as [Hk0 Htl].
    destruct (Z.ltb k k0) eqn:Elt.
    + apply Z.ltb_lt in Elt. simpl.
      split; [exact Hk |].
      split; [split; [simpl; lia | destruct Hk0; auto] | exact Htl].
    + destruct (Z.eqb k k0) eqn:Eeq.
      * apply Z.eqb_eq in Eeq. subst k0. simpl.
        split; [exact Hk | exact Htl].
      * apply Z.ltb_ge in Elt. apply Z.eqb_neq in Eeq.
        simpl. split; [exact Hk0 |].
        apply IH; [split; [simpl; lia | destruct Hk; auto] | exact Htl].
Qed.

Lemma list_insert_lookup : forall {V : Type} lo hi k (v : V) kvs,
  sorted_kvs lo hi kvs ->
  forall x, list_lookup x (list_insert k v kvs) =
            if Z.eqb x k then Some v else list_lookup x kvs.
Proof.
  intros V lo hi k v kvs. revert lo.
  induction kvs as [|[k0 v0] tl IH]; intros lo Hs x; simpl in *.
  - reflexivity.
  - destruct Hs as [Hk0 Htl].
    destruct (Z.ltb k k0) eqn:Elt.
    + simpl. destruct (Z.eqb x k); auto.
    + destruct (Z.eqb k k0) eqn:Eeq.
      * apply Z.eqb_eq in Eeq. subst k0. simpl.
        destruct (Z.eqb x k); auto.
      * simpl. destruct (Z.eqb x k0) eqn:Exk0.
        -- apply Z.eqb_eq in Exk0. subst x.
           destruct (Z.eqb k0 k) eqn:Ek0k; auto.
           apply Z.eqb_eq in Ek0k. subst k0. rewrite Z.eqb_refl in Eeq. discriminate.
        -- eapply IH; eauto.
Qed.

Lemma list_insert_length : forall {V : Type} k (v : V) kvs,
  (length kvs <= length (list_insert k v kvs) <= S (length kvs))%nat.
Proof.
  intros V k v kvs. induction kvs as [|[k0 v0] tl IH]; simpl.
  - lia.
  - destruct (Z.ltb k k0); simpl; try lia.
    destruct (Z.eqb k k0); simpl; lia.
Qed.

Lemma list_delete_sorted : forall {V : Type} lo hi k (kvs : list (Z * V)),
  sorted_kvs lo hi kvs ->
  sorted_kvs lo hi (list_delete k kvs).
Proof.
  intros V lo hi k kvs. revert lo.
  induction kvs as [|[k0 v0] tl IH]; intros lo Hs; simpl in *; auto.
  destruct Hs as [Hk0 Htl].
  destruct (Z.eqb k k0) eqn:Eeq.
  - eapply sorted_kvs_weaken_lo; [| exact Htl].
    destruct lo; destruct Hk0 as [Hlo _]; simpl in *; auto; lia.
  - destruct (Z.ltb k k0); simpl.
    + split; auto.
    + split; [exact Hk0 | eapply IH; eauto].
Qed.

Lemma list_delete_lookup : forall {V : Type} lo hi k (kvs : list (Z * V)),
  sorted_kvs lo hi kvs ->
  forall x, list_lookup x (list_delete k kvs) =
            if Z.eqb x k then None else list_lookup x kvs.
Proof.
  intros V lo hi k kvs. revert lo.
  induction kvs as [|[k0 v0] tl IH]; intros lo Hs x; simpl in *.
  - destruct (Z.eqb x k); reflexivity.
  - destruct Hs as [Hk0 Htl].
    destruct (Z.eqb k k0) eqn:Eeq.
    + apply Z.eqb_eq in Eeq. subst k0.
      destruct (Z.eqb x k) eqn:Exk.
      * apply Z.eqb_eq in Exk. subst x.
        eapply sorted_kvs_lookup_none_out_lo; [exact Htl | lia].
      * reflexivity.
    + destruct (Z.ltb k k0) eqn:Elt; simpl.
      * destruct (Z.eqb x k0) eqn:Exk0.
        -- apply Z.eqb_eq in Exk0. subst x.
           destruct (Z.eqb k0 k) eqn:Ek0k; auto.
           apply Z.eqb_eq in Ek0k. subst. rewrite Z.eqb_refl in Eeq. discriminate.
        -- destruct (Z.eqb x k) eqn:Exk; auto.
           apply Z.eqb_eq in Exk. subst x.
           apply Z.ltb_lt in Elt.
           eapply sorted_kvs_lookup_none_out_lo; [exact Htl | lia].
      * destruct (Z.eqb x k0) eqn:Exk0.
        -- apply Z.eqb_eq in Exk0. subst x.
           destruct (Z.eqb k0 k) eqn:Ek0k; auto.
           apply Z.eqb_eq in Ek0k. subst. rewrite Z.eqb_refl in Eeq. discriminate.
        -- eapply IH; eauto.
Qed.

Lemma list_delete_length : forall {V : Type} k (kvs : list (Z * V)),
  (length kvs <= S (length (list_delete k kvs)))%nat /\
  (length (list_delete k kvs) <= length kvs)%nat.
Proof.
  intros V k kvs. induction kvs as [|[k0 v0] tl IH]; simpl.
  - lia.
  - destruct (Z.eqb k k0); simpl; try lia.
    destruct (Z.ltb k k0); simpl; lia.
Qed.

Lemma sorted_kvs_app : forall {V : Type} lo mid hi (l1 l2 : list (Z * V)),
  sorted_kvs lo (Some mid) l1 ->
  sorted_kvs (Some mid) hi l2 ->
  in_bounds lo hi mid ->
  sorted_kvs lo hi (l1 ++ l2).
Proof.
  intros V lo mid hi l1 l2. revert lo.
  induction l1 as [|[k0 v0] tl IH]; intros lo H1 H2 Hmid; simpl in *.
  - eapply sorted_kvs_weaken_lo; [| exact H2].
    destruct lo; destruct Hmid as [Hlo _]; simpl in *; auto.
  - destruct H1 as [[Hlo Hk0] Htl]. simpl in Hk0.
    split.
    + split; [exact Hlo | destruct Hmid as [_ Hhi]; destruct hi; simpl in *; try exact I; lia].
    + apply IH; auto. split; [simpl; lia | destruct Hmid; auto].
Qed.

(* B+-tree node datatype: Leaf holds (key, value) pairs;
   Internal c0 [(k1, c1); ...; (km, cm)] holds m separator keys and m+1 children. *)
Unset Elimination Schemes.
Inductive node (V : Type) : Type :=
  | Leaf : list (Z * V) -> node V
  | Internal : node V -> list (Z * node V) -> node V.
Set Elimination Schemes.

Arguments Leaf {V} _.
Arguments Internal {V} _ _.

Definition node_keys {V : Type} (n : node V) : nat :=
  match n with
  | Leaf kvs => length kvs
  | Internal _ kcs => length kcs
  end.

Fixpoint entries {V : Type} (n : node V) : list (Z * V) :=
  match n with
  | Leaf kvs => kvs
  | Internal c0 kcs =>
      entries c0 ++
      (fix go (xs : list (Z * node V)) : list (Z * V) :=
         match xs with
         | [] => []
         | (_, c) :: rest => entries c ++ go rest
         end) kcs
  end.

Definition to_map {V : Type} (n : node V) : fmap V :=
  fun k => list_lookup k (entries n).

(* Structural invariants parameterized by height h, bounds (lo, hi), and min_cap. *)
Fixpoint wf_children {V : Type}
  (wf_sub : option Z -> option Z -> node V -> Prop)
  (lo hi : option Z) (c0 : node V) (kcs : list (Z * node V)) : Prop :=
  match kcs with
  | [] => wf_sub lo hi c0
  | (k1, c1) :: rest =>
      in_bounds lo hi k1 /\
      wf_sub lo (Some k1) c0 /\
      wf_children wf_sub (Some k1) hi c1 rest
  end.

Fixpoint wf_node {V : Type} (h : nat) (lo hi : option Z) (min_cap : nat) (n : node V) : Prop :=
  match h, n with
  | O, Leaf kvs =>
      sorted_kvs lo hi kvs /\
      (min_cap <= length kvs <= max_keys)%nat
  | S h', Internal c0 kcs =>
      (1 <= length kcs)%nat /\
      (min_cap <= length kcs <= max_keys)%nat /\
      wf_children (fun l u c => wf_node h' l u min_keys c) lo hi c0 kcs
  | _, _ => False
  end.

Definition wf_root {V : Type} (n : node V) : Prop :=
  exists h : nat,
    match n with
    | Leaf _ => h = O /\ wf_node O None None O n
    | Internal _ _ => wf_node h None None 1%nat n
    end.

(* Bounds and sortedness lemmas for entries of well-formed trees. *)
Lemma wf_node_entries_sorted : forall {V : Type} h lo hi min_cap (n : node V),
  wf_node h lo hi min_cap n ->
  sorted_kvs lo hi (entries n).
Proof.
  intros V h. induction h as [|h' IH]; intros lo hi min_cap n Hwf.
  - destruct n as [kvs|]; try contradiction.
    simpl in Hwf. destruct Hwf as [Hs _]. exact Hs.
  - destruct n as [|c0 kcs]; try contradiction.
    simpl in Hwf. destruct Hwf as [_ [_ Hch]].
    simpl.
    assert (Hgo : forall lo0 (c : node V) (xs : list (Z * node V)),
              wf_children (fun l u sub => wf_node h' l u min_keys sub) lo0 hi c xs ->
              sorted_kvs lo0 hi
                (entries c ++ (fix go (ys : list (Z * node V)) : list (Z * V) :=
                                 match ys with
                                 | [] => []
                                 | (_, sub) :: rest => entries sub ++ go rest
                                 end) xs)).
    { intros lo0 c xs. revert lo0 c.
      induction xs as [|[k1 c1] rest IHx]; intros lo0 c Hc; simpl in *.
      - rewrite app_nil_r. eapply IH; eauto.
      - destruct Hc as [Hk1 [Hc Hrest]].
        eapply sorted_kvs_app.
        + eapply IH; eauto.
        + apply IHx; exact Hrest.
        + exact Hk1. }
    apply (Hgo lo c0 kcs Hch).
Qed.

Lemma wf_children_tail_sorted : forall {V : Type} h' lo hi (c1 : node V) rest,
  wf_children (fun l u sub => wf_node h' l u min_keys sub) lo hi c1 rest ->
  sorted_kvs lo hi
    (entries c1 ++ (fix go (ys : list (Z * node V)) : list (Z * V) :=
                      match ys with
                      | [] => []
                      | (_, sub) :: rest0 => entries sub ++ go rest0
                      end) rest).
Proof.
  intros V h' lo hi c1 rest. revert lo c1.
  induction rest as [|[k2 c2] tl IH]; intros lo c1 Hr; simpl in *.
  - rewrite app_nil_r. eapply wf_node_entries_sorted; eauto.
  - destruct Hr as [Hk2 [Hc1 Htl]].
    eapply sorted_kvs_app.
    + eapply wf_node_entries_sorted; eauto.
    + apply IH; exact Htl.
    + exact Hk2.
Qed.

Lemma wf_node_weaken_bounds : forall {V : Type} h lo lo' hi hi' min_cap (n : node V),
  (match lo, lo' with None, _ => True | Some a, Some a' => a <= a' | Some _, None => False end) ->
  (match hi, hi' with None, _ => True | Some b, Some b' => b' <= b | Some _, None => False end) ->
  wf_node h lo' hi' min_cap n ->
  wf_node h lo hi min_cap n.
Proof.
  intros V h. induction h as [|h' IH]; intros lo lo' hi hi' min_cap n Hlo Hhi Hwf.
  - destruct n as [kvs|]; try contradiction.
    simpl in *. destruct Hwf as [Hs Hlen]. split; auto.
    eapply sorted_kvs_weaken_lo; [exact Hlo |].
    eapply sorted_kvs_weaken_hi; [exact Hhi | exact Hs].
  - destruct n as [|c0 kcs]; try contradiction.
    simpl in *. destruct Hwf as [H1 [H2 Hch]]. split; [exact H1 | split; [exact H2 |]].
    clear H1 H2.
    destruct kcs as [|[k1 c1] rest]; simpl in *.
    + eapply IH; eauto.
    + destruct Hch as [Hk1 [Hc0 Hrest]]. split; [eapply in_bounds_weaken; eauto |].
      split; [eapply IH with (lo' := lo') (hi' := Some k1); [exact Hlo | simpl; lia | exact Hc0] |].
      clear Hk1 Hc0. revert k1 c1 Hrest.
      induction rest as [|[k2 c2] tl IHr]; intros k1 c1 Hrest; simpl in *.
      * eapply IH with (lo' := Some k1) (hi' := hi'); [simpl; lia | exact Hhi | exact Hrest].
      * destruct Hrest as [Hk2 [Hc1 Htl]].
        split; [eapply in_bounds_weaken with (lo' := Some k1) (hi' := hi'); [simpl; lia | exact Hhi | exact Hk2] |].
        split; [exact Hc1 | apply IHr; exact Htl].
Qed.

Lemma wf_node_nonempty_bounds : forall {V : Type} h a b min_cap (n : node V),
  (1 <= min_cap)%nat ->
  wf_node h (Some a) (Some b) min_cap n ->
  a < b.
Proof.
  intros V [|h'] a b min_cap n Hmin Hwf; destruct n; try contradiction; simpl in Hwf.
  - destruct Hwf as [Hs Hlen]. destruct l as [|[k v] tl]; simpl in Hlen; try lia.
    simpl in Hs. destruct Hs as [[Ha Hb] _]. simpl in Ha, Hb. lia.
  - destruct Hwf as [Hne [_ Hch]]. destruct l as [|[k c] tl]; simpl in Hne; try lia.
    simpl in Hch. destruct Hch as [[Ha Hb] _]. simpl in Ha, Hb. lia.
Qed.

Lemma wf_node_strengthen_cap : forall {V : Type} h lo hi m1 m2 (n : node V),
  wf_node h lo hi m1 n -> (m2 <= node_keys n)%nat -> wf_node h lo hi m2 n.
Proof.
  intros V [|h'] lo hi m1 m2 [kvs|c0 kcs] Hwf Hle; try contradiction; simpl in *.
  - destruct Hwf as [Hs Hlen]. split; [exact Hs | lia].
  - destruct Hwf as [Hne [Hlen Hch]]. split; [exact Hne | split; [lia | exact Hch]].
Qed.

(* Lookup in B+-tree. *)
Fixpoint lookup_child {V : Type} (k : Z) (c0 : node V) (kcs : list (Z * node V)) : node V :=
  match kcs with
  | [] => c0
  | (k1, c1) :: rest =>
      if Z.ltb k k1 then c0 else lookup_child k c1 rest
  end.

Fixpoint lookup {V : Type} (k : Z) (n : node V) : option V :=
  match n with
  | Leaf kvs => list_lookup k kvs
  | Internal c0 kcs =>
      match kcs with
      | [] => lookup k c0
      | (k1, c1) :: rest =>
          if Z.ltb k k1 then lookup k c0
          else
            (fix go (c_cur : option V) (xs : list (Z * node V)) : option V :=
               match xs with
               | [] => c_cur
               | (ki, ci) :: tl =>
                   if Z.ltb k ki then c_cur
                   else go (lookup k ci) tl
               end) (lookup k c1) rest
      end
  end.

Lemma lookup_internal_eq : forall {V : Type} (k : Z) (c0 : node V) kcs,
  lookup k (Internal c0 kcs) = lookup k (lookup_child k c0 kcs).
Proof.
  intros V k c0 kcs.
  destruct kcs as [|[k1 c1] rest]; simpl; auto.
  destruct (Z.ltb k k1); auto.
  assert (Hgo : forall (c_acc : node V) (xs : list (Z * node V)),
            (fix go (c_cur : option V) (ys : list (Z * node V)) : option V :=
               match ys with
               | [] => c_cur
               | (ki, ci) :: tl =>
                   if Z.ltb k ki then c_cur else go (lookup k ci) tl
               end) (lookup k c_acc) xs =
            lookup k (lookup_child k c_acc xs)).
  { intros c_acc xs. revert c_acc.
    induction xs as [|[ki ci] tl IH]; intros c_acc; simpl; auto.
    destruct (Z.ltb k ki); auto. }
  apply Hgo.
Qed.

Theorem lookup_correct : forall {V : Type} h lo hi min_cap (n : node V),
  wf_node h lo hi min_cap n ->
  forall k : Z, lookup k n = to_map n k.
Proof.
  intros V h. induction h as [|h' IH]; intros lo hi min_cap n Hwf k.
  - destruct n as [kvs|]; try contradiction. reflexivity.
  - destruct n as [|c0 kcs]; try contradiction.
    simpl in Hwf. destruct Hwf as [_ [_ Hch]].
    unfold to_map. rewrite lookup_internal_eq. simpl.
    assert (Hgo : forall lo0 (c : node V) (xs : list (Z * node V)),
              wf_children (fun l u sub => wf_node h' l u min_keys sub) lo0 hi c xs ->
              lookup k (lookup_child k c xs) =
              list_lookup k
                (entries c ++ (fix go (ys : list (Z * node V)) : list (Z * V) :=
                                 match ys with
                                 | [] => []
                                 | (_, sub) :: rest => entries sub ++ go rest
                                 end) xs)).
    { intros lo0 c xs. revert lo0 c.
      induction xs as [|[k1 c1] rest IHx]; intros lo0 c Hc; simpl in *.
      - rewrite app_nil_r. eapply IH; eauto.
      - destruct Hc as [Hk1 [Hc Hrest]].
        rewrite list_lookup_app.
        destruct (Z.ltb k k1) eqn:Elt.
        + apply Z.ltb_lt in Elt.
          erewrite (IH lo0 (Some k1) min_keys c Hc k).
          unfold to_map.
          assert (Hrest_sorted : sorted_kvs (Some k1) hi
                   ((fix go (ys : list (Z * node V)) : list (Z * V) :=
                       match ys with
                       | [] => []
                       | (_, sub) :: rest0 => entries sub ++ go rest0
                       end) ((k1, c1) :: rest))).
          { simpl. exact (wf_children_tail_sorted h' (Some k1) hi c1 rest Hrest). }
          assert (Hnone : list_lookup k
                   (entries c1 ++ (fix go (ys : list (Z * node V)) : list (Z * V) :=
                                     match ys with
                                     | [] => []
                                     | (_, sub) :: rest0 => entries sub ++ go rest0
                                     end) rest) = None).
          { eapply sorted_kvs_lookup_none_out_lo; [exact Hrest_sorted | exact Elt]. }
          destruct (list_lookup k (entries c)); auto.
        + apply Z.ltb_ge in Elt.
          assert (Hc_sorted : sorted_kvs lo0 (Some k1) (entries c)).
          { eapply wf_node_entries_sorted; eauto. }
          erewrite (sorted_kvs_lookup_none_out_hi lo0 (entries c) k k1 Hc_sorted Elt).
          apply (IHx (Some k1) c1 Hrest). }
    apply (Hgo lo c0 kcs Hch).
Qed.

Corollary root_lookup_correct : forall {V : Type} (n : node V),
  wf_root n -> forall k : Z, lookup k n = to_map n k.
Proof.
  intros V n [h Hwf] k.
  destruct n.
  - destruct Hwf as [_ Hwf]. eapply lookup_correct; eauto.
  - eapply lookup_correct; eauto.
Qed.

(* Insertion with node splitting. *)
Inductive ins_res (V : Type) : Type :=
  | InsSingle : node V -> ins_res V
  | InsSplit  : node V -> Z -> node V -> ins_res V.

Arguments InsSingle {V} _.
Arguments InsSplit {V} _ _ _.

Definition split_leaf {V : Type} (kvs : list (Z * V)) : ins_res V :=
  match kvs with
  | p0 :: p1 :: (k2, v2) :: tl =>
      InsSplit (Leaf [p0; p1]) k2 (Leaf ((k2, v2) :: tl))
  | _ => InsSingle (Leaf kvs)
  end.

Definition split_internal {V : Type} (c0 : node V) (kcs : list (Z * node V)) : ins_res V :=
  match kcs with
  | p0 :: p1 :: (k2, c2) :: rest =>
      InsSplit (Internal c0 [p0; p1]) k2 (Internal c2 rest)
  | _ => InsSingle (Internal c0 kcs)
  end.

Fixpoint insert_children {V : Type}
  (rec : Z -> V -> node V -> ins_res V)
  (k : Z) (v : V) (c0 : node V) (kcs : list (Z * node V))
  : node V * list (Z * node V) :=
  match kcs with
  | [] =>
      match rec k v c0 with
      | InsSingle c0' => (c0', [])
      | InsSplit l sep r => (l, [(sep, r)])
      end
  | (k1, c1) :: rest =>
      if Z.ltb k k1 then
        match rec k v c0 with
        | InsSingle c0' => (c0', (k1, c1) :: rest)
        | InsSplit l sep r => (l, (sep, r) :: (k1, c1) :: rest)
        end
      else
        let (c1', rest') := insert_children rec k v c1 rest in
        (c0, (k1, c1') :: rest')
  end.

Fixpoint insert_rec {V : Type} (k : Z) (v : V) (n : node V) : ins_res V :=
  match n with
  | Leaf kvs =>
      let kvs' := list_insert k v kvs in
      if Nat.leb (length kvs') max_keys then InsSingle (Leaf kvs')
      else split_leaf kvs'
  | Internal c0 kcs =>
      let (c0', kcs') :=
        match kcs with
        | [] =>
            match insert_rec k v c0 with
            | InsSingle c0' => (c0', [])
            | InsSplit l sep r => (l, [(sep, r)])
            end
        | (k1, c1) :: rest =>
            if Z.ltb k k1 then
              match insert_rec k v c0 with
              | InsSingle c0' => (c0', (k1, c1) :: rest)
              | InsSplit l sep r => (l, (sep, r) :: (k1, c1) :: rest)
              end
            else
              let xs' :=
                (fix go (xs : list (Z * node V)) : list (Z * node V) :=
                   match xs with
                   | [] => []
                   | (ki, ci) :: tl =>
                       match tl with
                       | [] =>
                           match insert_rec k v ci with
                           | InsSingle ci' => [(ki, ci')]
                           | InsSplit l sep r => [(ki, l); (sep, r)]
                           end
                       | (kn, _) :: _ =>
                           if Z.ltb k kn then
                             match insert_rec k v ci with
                             | InsSingle ci' => (ki, ci') :: tl
                             | InsSplit l sep r => (ki, l) :: (sep, r) :: tl
                             end
                           else
                             (ki, ci) :: go tl
                       end
                   end) ((k1, c1) :: rest) in
              (c0, xs')
        end in
      if Nat.leb (length kcs') max_keys then InsSingle (Internal c0' kcs')
      else split_internal c0' kcs'
  end.

Lemma insert_rec_internal_eq : forall {V : Type} k (v : V) (c0 : node V) kcs,
  insert_rec k v (Internal c0 kcs) =
  let (c0', kcs') := insert_children insert_rec k v c0 kcs in
  if Nat.leb (length kcs') max_keys then InsSingle (Internal c0' kcs')
  else split_internal c0' kcs'.
Proof.
  intros V k v c0 kcs.
  assert (Hgo :
    forall k1 c1 rest,
      (fix go (xs : list (Z * node V)) : list (Z * node V) :=
         match xs with
         | [] => []
         | (ki, ci) :: tl =>
             match tl with
             | [] =>
                 match insert_rec k v ci with
                 | InsSingle ci' => [(ki, ci')]
                 | InsSplit l sep r => [(ki, l); (sep, r)]
                 end
             | (kn, _) :: _ =>
                 if Z.ltb k kn then
                   match insert_rec k v ci with
                   | InsSingle ci' => (ki, ci') :: tl
                   | InsSplit l sep r => (ki, l) :: (sep, r) :: tl
                   end
                 else
                   (ki, ci) :: go tl
             end
         end) ((k1, c1) :: rest) =
      let (c1', rest') := insert_children insert_rec k v c1 rest in
      (k1, c1') :: rest').
  { intros k1 c1 rest. revert k1 c1.
    induction rest as [|[k2 c2] tl IH]; intros k1 c1; simpl.
    - destruct (insert_rec k v c1); reflexivity.
    - destruct (Z.ltb k k2).
      + destruct (insert_rec k v c1); reflexivity.
      + rewrite (IH k2 c2).
        destruct (insert_children insert_rec k v c2 tl); reflexivity. }
  simpl. destruct kcs as [|[k1 c1] rest]; simpl; auto.
  destruct (Z.ltb k k1); auto.
  rewrite Hgo.
  destruct (insert_children insert_rec k v c1 rest); reflexivity.
Qed.

Definition insert {V : Type} (k : Z) (v : V) (n : node V) : node V :=
  match insert_rec k v n with
  | InsSingle n' => n'
  | InsSplit l sep r => Internal l [(sep, r)]
  end.

Definition res_entries {V : Type} (r : ins_res V) : list (Z * V) :=
  match r with
  | InsSingle n => entries n
  | InsSplit l _ r => entries l ++ entries r
  end.

Definition wf_ins_res {V : Type} (h : nat) (lo hi : option Z) (min_cap : nat) (r : ins_res V) : Prop :=
  match r with
  | InsSingle n' => wf_node h lo hi min_cap n'
  | InsSplit l sep r' =>
      in_bounds lo hi sep /\
      wf_node h lo (Some sep) min_keys l /\
      wf_node h (Some sep) hi min_keys r'
  end.

Lemma wf_ins_res_weaken : forall {V : Type} h lo hi m1 m2 (r : ins_res V),
  (m1 <= m2)%nat -> wf_ins_res h lo hi m2 r -> wf_ins_res h lo hi m1 r.
Proof.
  intros V h lo hi m1 m2 [n | l sep r] Hle H; simpl in *; auto.
  destruct h; destruct n; try contradiction; simpl in *; repeat destruct H as [? H];
    repeat split; auto; lia.
Qed.

Lemma split_leaf_wf : forall {V : Type} lo hi (kvs : list (Z * V)),
  sorted_kvs lo hi kvs ->
  length kvs = 5%nat ->
  wf_ins_res O lo hi min_keys (split_leaf kvs).
Proof.
  intros V lo hi kvs Hs Hlen.
  destruct kvs as [|[k0 v0] [|[k1 v1] [|[k2 v2] [|[k3 v3] [|[k4 v4] tl]]]]];
    simpl in Hlen; try discriminate.
  destruct tl; simpl in Hlen; try discriminate.
  simpl in *.
  destruct Hs as [[Hk0lo Hk0hi] [[Hk1lo Hk1hi] [[Hk2lo Hk2hi] [[Hk3lo Hk3hi] [[Hk4lo Hk4hi] _]]]]].
  unfold min_keys, max_keys, in_bounds, in_lo, in_hi in *.
  destruct lo; destruct hi; simpl in *; repeat split; auto; try lia.
Qed.

Lemma split_leaf_entries : forall {V : Type} (kvs : list (Z * V)),
  res_entries (split_leaf kvs) = kvs.
Proof.
  intros V [|[k0 v0] [|[k1 v1] [|[k2 v2] tl]]]; simpl; reflexivity.
Qed.

Lemma split_internal_wf : forall {V : Type} h' lo hi (c0 : node V) kcs,
  wf_children (fun l u sub => wf_node h' l u min_keys sub) lo hi c0 kcs ->
  length kcs = 5%nat ->
  wf_ins_res (S h') lo hi min_keys (split_internal c0 kcs).
Proof.
  intros V h' lo hi c0 kcs Hch Hlen.
  destruct kcs as [|[k0 c1] [|[k1 c2] [|[k2 c3] [|[k3 c4] [|[k4 c5] tl]]]]];
    simpl in Hlen; try discriminate.
  destruct tl; simpl in Hlen; try discriminate.
  simpl in Hch.
  destruct Hch as [Hk0 [Hc0 [Hk1 [Hc1 [Hk2 [Hc2 [Hk3 [Hc3 [Hk4 [Hc4 Hc5]]]]]]]]]].
  assert (H01 : k0 < k1) by (eapply (wf_node_nonempty_bounds h' k0 k1 min_keys c1); [unfold min_keys; lia | exact Hc1]).
  assert (H12 : k1 < k2) by (eapply (wf_node_nonempty_bounds h' k1 k2 min_keys c2); [unfold min_keys; lia | exact Hc2]).
  assert (H23 : k2 < k3) by (eapply (wf_node_nonempty_bounds h' k2 k3 min_keys c3); [unfold min_keys; lia | exact Hc3]).
  assert (H34 : k3 < k4) by (eapply (wf_node_nonempty_bounds h' k3 k4 min_keys c4); [unfold min_keys; lia | exact Hc4]).
  unfold min_keys, max_keys, in_bounds, in_lo, in_hi in *.
  destruct Hk0 as [Hk0a Hk0b]. destruct Hk1 as [Hk1a Hk1b].
  destruct Hk2 as [Hk2a Hk2b]. destruct Hk3 as [Hk3a Hk3b].
  destruct Hk4 as [Hk4a Hk4b].
  destruct lo; destruct hi; simpl in *;
  repeat split; unfold min_keys, max_keys in *; simpl; try lia; auto.
Qed.

Lemma split_internal_entries : forall {V : Type} (c0 : node V) kcs,
  res_entries (split_internal c0 kcs) = entries (Internal c0 kcs).
Proof.
  intros V c0 [|[k0 c1] [|[k1 c2] [|[k2 c3] rest]]]; simpl; try reflexivity.
  rewrite <- !app_assoc. reflexivity.
Qed.

Lemma insert_rec_correct : forall {V : Type} h lo hi min_cap (n : node V) k (v : V),
  wf_node h lo hi min_cap n ->
  in_bounds lo hi k ->
  (min_cap <= min_keys)%nat ->
  wf_ins_res h lo hi min_cap (insert_rec k v n) /\
  res_entries (insert_rec k v n) = list_insert k v (entries n).
Proof.
  intros V h. induction h as [|h' IH]; intros lo hi min_cap n k v Hwf Hk Hmin.
  - destruct n as [kvs|]; try contradiction.
    simpl in Hwf. destruct Hwf as [Hs [Hlo_len Hhi_len]].
    assert (Hlen := list_insert_length k v kvs).
    assert (Hs' : sorted_kvs lo hi (list_insert k v kvs)).
    { apply list_insert_sorted; auto. }
    unfold insert_rec.
    destruct (Nat.leb (length (list_insert k v kvs)) max_keys) eqn:Eleb.
    + apply Nat.leb_le in Eleb. simpl.
      split; simpl; [split; [exact Hs' | lia] | reflexivity].
    + apply Nat.leb_gt in Eleb.
      assert (Heq5 : length (list_insert k v kvs) = 5%nat).
      { unfold max_keys in *. lia. }
      split.
      * eapply wf_ins_res_weaken; [exact Hmin |].
        exact (split_leaf_wf lo hi (list_insert k v kvs) Hs' Heq5).
      * rewrite split_leaf_entries. reflexivity.
  - destruct n as [|c0 kcs]; try contradiction.
    simpl in Hwf. destruct Hwf as [Hne [[Hlo_len Hhi_len] Hch]].
    assert (Hchildren_ins :
      forall lo0 (c : node V) (xs : list (Z * node V)),
        wf_children (fun l u sub => wf_node h' l u min_keys sub) lo0 hi c xs ->
        in_bounds lo0 hi k ->
        (let (c', xs') := insert_children insert_rec k v c xs in
         wf_children (fun l u sub => wf_node h' l u min_keys sub) lo0 hi c' xs' /\
         (length xs <= length xs' <= S (length xs))%nat /\
         entries (Internal c' xs') = list_insert k v (entries (Internal c xs)))).
    { intros lo0 c xs. revert lo0 c.
      induction xs as [|[k1 c1] rest IHx]; intros lo0 c Hc Hk0; simpl in *.
      - specialize (IH lo0 hi min_keys c k v Hc Hk0 (le_n _)).
        destruct (insert_rec k v c) as [c' | l sep r]; destruct IH as [Hwf' Hent].
        + simpl in *. split; [exact Hwf' | split; [lia |]].
          simpl. rewrite ?app_nil_r. exact Hent.
        + simpl in *. destruct Hwf' as [Hsep [Hl Hr]].
          split; [split; [exact Hsep | split; [exact Hl | exact Hr]] | split; [lia |]].
          simpl. rewrite ?app_nil_r. exact Hent.
      - destruct Hc as [Hk1 [Hc Hrest]].
        destruct (Z.ltb k k1) eqn:Elt.
        + apply Z.ltb_lt in Elt.
          assert (Hk_c : in_bounds lo0 (Some k1) k).
          { destruct Hk0 as [Hlo0 _]. split; [exact Hlo0 | exact Elt]. }
          specialize (IH lo0 (Some k1) min_keys c k v Hc Hk_c (le_n _)).
          destruct (insert_rec k v c) as [c' | l sep r]; destruct IH as [Hwf' Hent].
          * simpl in *. split; [split; [exact Hk1 | split; [exact Hwf' | exact Hrest]] | split; [lia |]].
            simpl. rewrite Hent.
            assert (Hrest_s : sorted_kvs (Some k1) hi
                     ((fix go (ys : list (Z * node V)) : list (Z * V) :=
                         match ys with
                         | [] => []
                         | (_, sub) :: rest0 => entries sub ++ go rest0
                         end) ((k1, c1) :: rest))).
            { simpl. exact (wf_children_tail_sorted h' (Some k1) hi c1 rest Hrest). }
            clear -Hrest_s Elt.
            (* list_insert k v (a ++ b) = list_insert k v a ++ b when all keys in b >= k1 > k *)
            induction (entries c) as [|[ka va] ta IHa]; simpl in *.
            -- destruct ((fix go (ys : list (Z * node V)) : list (Z * V) :=
                           match ys with
                           | [] => []
                           | (_, sub) :: rest0 => entries sub ++ go rest0
                           end) ((k1, c1) :: rest)) as [|[kb vb] tb]; simpl; auto.
               destruct Hrest_s as [[Hlo _] _]. simpl in Hlo.
               assert (Hlt : (k <? kb) = true) by (apply Z.ltb_lt; lia).
               rewrite Hlt. reflexivity.
            -- destruct (Z.ltb k ka); simpl; auto.
               destruct (Z.eqb k ka); simpl; auto.
               rewrite IHa. reflexivity.
          * simpl in *. destruct Hwf' as [Hsep [Hl Hr]].
            split.
            -- split; [destruct Hsep as [Hsa Hsb]; destruct Hk1 as [Hka Hkb];
                       split; [exact Hsa | destruct hi; simpl in *; auto; lia] |].
               split; [exact Hl |].
               split; [destruct Hk1 as [Hka Hkb]; destruct Hsep as [Hsa Hsb];
                       split; simpl in *; auto; lia |].
               split; [exact Hr | exact Hrest].
            -- split; [lia |].
               simpl. rewrite app_assoc.
               replace (entries l ++ entries r) with (list_insert k v (entries c)) by (symmetry; exact Hent).
               assert (Hrest_s : sorted_kvs (Some k1) hi
                        (entries c1 ++ (fix go (ys : list (Z * node V)) : list (Z * V) :=
                                          match ys with
                                          | [] => []
                                          | (_, sub) :: rest0 => entries sub ++ go rest0
                                          end) rest)).
               { exact (wf_children_tail_sorted h' (Some k1) hi c1 rest Hrest). }
               clear -Hrest_s Elt.
               induction (entries c) as [|[ka va] ta IHa]; simpl in *.
               ++ destruct (entries c1 ++ _) as [|[kb vb] tb]; simpl; auto.
                  destruct Hrest_s as [[Hlo _] _]. simpl in Hlo.
                  assert (Hlt : (k <? kb) = true) by (apply Z.ltb_lt; lia).
                  rewrite Hlt. reflexivity.
               ++ destruct (Z.ltb k ka); simpl; auto.
                  destruct (Z.eqb k ka); simpl; auto.
                  rewrite IHa. reflexivity.
        + apply Z.ltb_ge in Elt.
          assert (Hk_r : in_bounds (Some k1) hi k).
          { destruct Hk0 as [_ Hhi0]. split; [exact Elt | exact Hhi0]. }
          specialize (IHx (Some k1) c1 Hrest Hk_r).
          destruct (insert_children insert_rec k v c1 rest) as [c1' rest'].
          destruct IHx as [Hrest' [Hlen' Hent']].
          split; [split; [exact Hk1 | split; [exact Hc | exact Hrest']] | split; [simpl in *; lia |]].
          simpl. rewrite Hent'.
          assert (Hc_s : sorted_kvs lo0 (Some k1) (entries c)).
          { eapply wf_node_entries_sorted; eauto. }
          clear -Hc_s Elt. revert lo0 Hc_s.
          induction (entries c) as [|[ka va] ta IHa]; intros lo0 Hc_s; simpl in *; auto.
          destruct Hc_s as [[_ Hka] Hta]. simpl in Hka.
          assert (Hlt : (k <? ka) = false) by (apply Z.ltb_ge; lia).
          assert (Heq : (k =? ka) = false) by (apply Z.eqb_neq; lia).
          rewrite Hlt, Heq, (IHa (Some (ka + 1)) Hta). reflexivity. }
    specialize (Hchildren_ins lo c0 kcs Hch Hk).
    rewrite insert_rec_internal_eq.
    destruct (insert_children insert_rec k v c0 kcs) as [c0' kcs'].
    destruct Hchildren_ins as [Hch' [Hlen' Hent']].
    destruct (Nat.leb (length kcs') max_keys) eqn:Eleb.
    + apply Nat.leb_le in Eleb. simpl.
      split; [simpl; repeat split; try lia; exact Hch' | exact Hent'].
    + apply Nat.leb_gt in Eleb.
      assert (Heq5 : length kcs' = 5%nat) by (unfold max_keys in *; lia).
      split.
      * eapply wf_ins_res_weaken; [exact Hmin |].
        exact (split_internal_wf h' lo hi c0' kcs' Hch' Heq5).
      * rewrite split_internal_entries. exact Hent'.
Qed.

Theorem insert_wf : forall {V : Type} (n : node V) k (v : V),
  wf_root n -> wf_root (insert k v n).
Proof.
  intros V n k v [h Hwf].
  unfold insert.
  destruct n.
  - destruct Hwf as [Hh Hwf]. subst h.
    pose proof (insert_rec_correct O None None O (Leaf l) k v Hwf ltac:(split; exact I) ltac:(unfold min_keys; lia)) as [Hres _].
    destruct (insert_rec k v (Leaf l)) as [n' | l0 sep r0]; simpl in Hres.
    + exists O. destruct n'; try contradiction. split; auto.
    + exists 1%nat. destruct Hres as [Hsep [Hl Hr]].
      simpl. split; [lia | split; [unfold max_keys; lia | split; [exact Hsep | split; [exact Hl | exact Hr]]]].
  - pose proof (insert_rec_correct h None None 1%nat (Internal n l) k v Hwf ltac:(split; exact I) ltac:(unfold min_keys; lia)) as [Hres _].
    destruct (insert_rec k v (Internal n l)) as [n' | l0 sep r0]; simpl in Hres.
    + exists h. destruct h; try contradiction. destruct n'; try contradiction. exact Hres.
    + exists (S h). destruct Hres as [Hsep [Hl Hr]].
      simpl. split; [lia | split; [unfold max_keys; lia | split; [exact Hsep | split; [exact Hl | exact Hr]]]].
Qed.

Theorem insert_map : forall {V : Type} (n : node V) k (v : V),
  wf_root n -> map_eq (to_map (insert k v n)) (map_update k v (to_map n)).
Proof.
  intros V n k v [h Hwf] x.
  unfold insert, to_map, map_update.
  assert (Hs : sorted_kvs None None (entries n)).
  { destruct n; [destruct Hwf as [_ Hwf] |]; eapply wf_node_entries_sorted; eauto. }
  assert (Hent : entries (match insert_rec k v n with
                          | InsSingle n' => n'
                          | InsSplit l sep r => Internal l [(sep, r)]
                          end) = list_insert k v (entries n)).
  { destruct n.
    - destruct Hwf as [_ Hwf].
      pose proof (insert_rec_correct O None None O (Leaf l) k v Hwf ltac:(split; exact I) ltac:(unfold min_keys; lia)) as [_ Hent].
      destruct (insert_rec k v (Leaf l)); simpl in *; try rewrite app_nil_r; exact Hent.
    - pose proof (insert_rec_correct h None None 1%nat (Internal n l) k v Hwf ltac:(split; exact I) ltac:(unfold min_keys; lia)) as [_ Hent].
      destruct (insert_rec k v (Internal n l)); simpl in *; try rewrite app_nil_r; exact Hent. }
  rewrite Hent.
  eapply list_insert_lookup; eauto.
Qed.

(* Deletion with left/right sibling borrow, sibling merge, and root collapse. *)
Definition merge_or_borrow_first {V : Type} (c0 : node V) (k1 : Z) (c1 : node V)
  : node V * option (Z * node V) :=
  match c0, c1 with
  | Leaf l0, Leaf l1 =>
      match l1 with
      | (ka, va) :: (kb, vb) :: tl1 =>
          if Nat.leb 3%nat (length l1) then
            (Leaf (l0 ++ [(ka, va)]), Some (kb, Leaf ((kb, vb) :: tl1)))
          else
            (Leaf (l0 ++ l1), None)
      | _ => (Leaf (l0 ++ l1), None)
      end
  | Internal c00 kcs0, Internal c10 kcs1 =>
      match kcs1 with
      | (k1', c1') :: rest1 =>
          if Nat.leb 3%nat (length kcs1) then
            (Internal c00 (kcs0 ++ [(k1, c10)]), Some (k1', Internal c1' rest1))
          else
            (Internal c00 (kcs0 ++ (k1, c10) :: kcs1), None)
      | _ => (Internal c00 (kcs0 ++ (k1, c10) :: kcs1), None)
      end
  | _, _ => (c0, Some (k1, c1))
  end.

Fixpoint pop_last {A : Type} (xs : list A) : option (list A * A) :=
  match xs with
  | [] => None
  | [x] => Some ([], x)
  | x :: rest =>
      match pop_last rest with
      | None => None
      | Some (pre, last) => Some (x :: pre, last)
      end
  end.

Definition merge_or_borrow_left {V : Type} (left : node V) (ki : Z) (ci : node V)
  : node V * option (Z * node V) :=
  match left, ci with
  | Leaf ll, Leaf lr =>
      if Nat.leb 3%nat (length ll) then
        match pop_last ll with
        | Some (pre, (klast, vlast)) =>
            (Leaf pre, Some (klast, Leaf ((klast, vlast) :: lr)))
        | None => (Leaf (ll ++ lr), None)
        end
      else
        (Leaf (ll ++ lr), None)
  | Internal lc0 lkcs, Internal rc0 rkcs =>
      if Nat.leb 3%nat (length lkcs) then
        match pop_last lkcs with
        | Some (pre, (klast, clast)) =>
            (Internal lc0 pre, Some (klast, Internal clast ((ki, rc0) :: rkcs)))
        | None => (Internal lc0 (lkcs ++ (ki, rc0) :: rkcs), None)
        end
      else
        (Internal lc0 (lkcs ++ (ki, rc0) :: rkcs), None)
  | _, _ => (left, Some (ki, ci))
  end.

Fixpoint delete_children {V : Type}
  (rec : Z -> node V -> node V)
  (k : Z) (c0 : node V) (kcs : list (Z * node V))
  : node V * list (Z * node V) :=
  match kcs with
  | [] => (rec k c0, [])
  | (k1, c1) :: rest =>
      if Z.ltb k k1 then
        let c0' := rec k c0 in
        if Nat.ltb (node_keys c0') min_keys then
          match merge_or_borrow_first c0' k1 c1 with
          | (c0'', Some (k1', c1')) => (c0'', (k1', c1') :: rest)
          | (c0'', None) => (c0'', rest)
          end
        else
          (c0', (k1, c1) :: rest)
      else
        match rest with
        | [] =>
            let c1' := rec k c1 in
            if Nat.ltb (node_keys c1') min_keys then
              match merge_or_borrow_left c0 k1 c1' with
              | (c0', Some (k1', c1'')) => (c0', [(k1', c1'')])
              | (c0', None) => (c0', [])
              end
            else
              (c0, [(k1, c1')])
        | (k2, c2) :: _ =>
            if Z.ltb k k2 then
              let c1' := rec k c1 in
              if Nat.ltb (node_keys c1') min_keys then
                match merge_or_borrow_left c0 k1 c1' with
                | (c0', Some (k1', c1'')) => (c0', (k1', c1'') :: rest)
                | (c0', None) => (c0', rest)
                end
              else
                (c0, (k1, c1') :: rest)
            else
              let (c1', rest') := delete_children rec k c1 rest in
              (c0, (k1, c1') :: rest')
        end
  end.

Fixpoint delete_rec {V : Type} (k : Z) (n : node V) : node V :=
  match n with
  | Leaf kvs => Leaf (list_delete k kvs)
  | Internal c0 kcs =>
      let (c0', kcs') :=
        match kcs with
        | [] => (delete_rec k c0, [])
        | (k1, c1) :: rest =>
            if Z.ltb k k1 then
              let c0' := delete_rec k c0 in
              if Nat.ltb (node_keys c0') min_keys then
                match merge_or_borrow_first c0' k1 c1 with
                | (c0'', Some (k1', c1')) => (c0'', (k1', c1') :: rest)
                | (c0'', None) => (c0'', rest)
                end
              else
                (c0', (k1, c1) :: rest)
            else
              match rest with
              | [] =>
                  let c1' := delete_rec k c1 in
                  if Nat.ltb (node_keys c1') min_keys then
                    match merge_or_borrow_left c0 k1 c1' with
                    | (c0', Some (k1', c1'')) => (c0', [(k1', c1'')])
                    | (c0', None) => (c0', [])
                    end
                  else
                    (c0, [(k1, c1')])
              | (k2, c2) :: _ =>
                  if Z.ltb k k2 then
                    let c1' := delete_rec k c1 in
                    if Nat.ltb (node_keys c1') min_keys then
                      match merge_or_borrow_left c0 k1 c1' with
                      | (c0', Some (k1', c1'')) => (c0', (k1', c1'') :: rest)
                      | (c0', None) => (c0', rest)
                      end
                    else
                      (c0, (k1, c1') :: rest)
                  else
                    let xs' :=
                      (fix go (xs : list (Z * node V)) : list (Z * node V) :=
                         match xs with
                         | [] => []
                         | (ki, ci) :: tl =>
                             match tl with
                             | [] => [(ki, ci)]
                             | (kn, cn) :: rest2 =>
                                 match rest2 with
                                 | [] =>
                                     let cn' := delete_rec k cn in
                                     if Nat.ltb (node_keys cn') min_keys then
                                       match merge_or_borrow_left ci kn cn' with
                                       | (ci', Some (kn', cn'')) => [(ki, ci'); (kn', cn'')]
                                       | (ci', None) => [(ki, ci')]
                                       end
                                     else
                                       [(ki, ci); (kn, cn')]
                                 | (km, _) :: _ =>
                                     if Z.ltb k km then
                                       let cn' := delete_rec k cn in
                                       if Nat.ltb (node_keys cn') min_keys then
                                         match merge_or_borrow_left ci kn cn' with
                                         | (ci', Some (kn', cn'')) => (ki, ci') :: (kn', cn'') :: rest2
                                         | (ci', None) => (ki, ci') :: rest2
                                         end
                                       else
                                         (ki, ci) :: (kn, cn') :: rest2
                                     else
                                       (ki, ci) :: go tl
                                 end
                             end
                         end) ((k1, c1) :: rest) in
                    (c0, xs')
              end
        end in
      Internal c0' kcs'
  end.

Lemma delete_rec_internal_eq : forall {V : Type} k (c0 : node V) kcs,
  delete_rec k (Internal c0 kcs) =
  let (c0', kcs') := delete_children delete_rec k c0 kcs in
  Internal c0' kcs'.
Proof.
  intros V k c0 kcs.
  assert (Hgo :
    forall k1 c1 k2 c2 rest2,
      (Z.ltb k k2 = false) ->
      (fix go (xs : list (Z * node V)) : list (Z * node V) :=
         match xs with
         | [] => []
         | (ki, ci) :: tl =>
             match tl with
             | [] => [(ki, ci)]
             | (kn, cn) :: r2 =>
                 match r2 with
                 | [] =>
                     let cn' := delete_rec k cn in
                     if Nat.ltb (node_keys cn') min_keys then
                       match merge_or_borrow_left ci kn cn' with
                       | (ci', Some (kn', cn'')) => [(ki, ci'); (kn', cn'')]
                       | (ci', None) => [(ki, ci')]
                       end
                     else
                       [(ki, ci); (kn, cn')]
                 | (km, _) :: _ =>
                     if Z.ltb k km then
                       let cn' := delete_rec k cn in
                       if Nat.ltb (node_keys cn') min_keys then
                         match merge_or_borrow_left ci kn cn' with
                         | (ci', Some (kn', cn'')) => (ki, ci') :: (kn', cn'') :: r2
                         | (ci', None) => (ki, ci') :: r2
                         end
                       else
                         (ki, ci) :: (kn, cn') :: r2
                     else
                       (ki, ci) :: go tl
                 end
             end
         end) ((k1, c1) :: (k2, c2) :: rest2) =
      let (c1', rest') := delete_children delete_rec k c1 ((k2, c2) :: rest2) in
      (k1, c1') :: rest').
  { intros k1 c1 k2 c2 rest2. revert k1 c1 k2 c2.
    induction rest2 as [|[k3 c3] tl IH]; intros k1 c1 k2 c2 Hge; simpl in *.
    - rewrite Hge.
      destruct (Nat.ltb (node_keys (delete_rec k c2)) min_keys); auto.
      destruct (merge_or_borrow_left c1 k2 (delete_rec k c2)) as [ci' [[kn' cn'']|]]; auto.
    - rewrite Hge.
      destruct (Z.ltb k k3) eqn:Elt3.
      + destruct (Nat.ltb (node_keys (delete_rec k c2)) min_keys); auto.
        destruct (merge_or_borrow_left c1 k2 (delete_rec k c2)) as [ci' [[kn' cn'']|]]; auto.
      + specialize (IH k2 c2 k3 c3 Elt3).
        rewrite Elt3 in IH. rewrite IH.
        match goal with |- _ = let (_, _) := (let (_, _) := ?X in _) in _ => destruct X end.
        reflexivity. }
  destruct kcs as [|[k1 c1] rest].
  - reflexivity.
  - unfold delete_rec; fold (@delete_rec V).
    destruct (Z.ltb k k1) eqn:Elt1; [simpl; rewrite Elt1; reflexivity |].
    destruct rest as [|[k2 c2] rest2]; [simpl; rewrite Elt1; reflexivity |].
    destruct (Z.ltb k k2) eqn:Elt2; [simpl; rewrite Elt1, Elt2; reflexivity |].
    pose proof (Hgo k1 c1 k2 c2 rest2 Elt2) as Hrew.
    simpl. rewrite Elt1, Elt2.
    simpl in Hrew. rewrite Elt2 in Hrew.
    rewrite Hrew.
    match goal with |- _ = let (_, _) := (let (_, _) := ?X in _) in _ => destruct X end.
    reflexivity.
Qed.

Definition delete {V : Type} (k : Z) (n : node V) : node V :=
  match delete_rec k n with
  | Internal c0 [] => c0
  | other => other
  end.

(* Rebalance lemmas for borrow/merge. *)
Lemma pop_last_app : forall {A : Type} (xs pre : list A) (last : A),
  pop_last xs = Some (pre, last) -> xs = pre ++ [last].
Proof.
  intros A xs. induction xs as [|x tl IH]; intros pre last H; simpl in *.
  - discriminate.
  - destruct tl as [|y tl'].
    + injection H as Hp Hl. subst. reflexivity.
    + destruct (pop_last (y :: tl')) as [[p l]|] eqn:E; try discriminate.
      injection H as Hp Hl. subst pre last.
      simpl. f_equal. apply IH. reflexivity.
Qed.

Lemma pop_last_length : forall {A : Type} (xs : list A),
  (1 <= length xs)%nat ->
  exists pre last, pop_last xs = Some (pre, last) /\ length xs = S (length pre).
Proof.
  intros A xs. induction xs as [|x tl IH]; intros Hlen; simpl in *.
  - lia.
  - destruct tl as [|y tl'].
    + exists [], x. simpl. split; reflexivity.
    + assert (Htl : (1 <= length (y :: tl'))%nat) by (simpl; lia).
      destruct (IH Htl) as [pre [last [Ep El]]].
      rewrite Ep. exists (x :: pre), last. simpl in *. split; [reflexivity | lia].
Qed.

Lemma pop_last_sorted_kvs : forall {V : Type} lo hi (xs pre : list (Z * V)) (kl : Z) (vl : V),
  sorted_kvs lo hi xs ->
  pop_last xs = Some (pre, (kl, vl)) ->
  in_bounds lo hi kl /\
  sorted_kvs lo (Some kl) pre /\
  (match lo with None => True | Some a => a <= kl end) /\
  (forall k' v', In (k', v') pre -> k' < kl).
Proof.
  intros V lo hi xs. revert lo.
  induction xs as [|[k0 v0] tl IH]; intros lo pre kl vl Hs Hpop; simpl in *.
  - discriminate.
  - destruct tl as [|[k1 v1] tl'].
    + injection Hpop as Hp Hk Hv. subst pre kl vl.
      destruct Hs as [[Hlo Hhi] _]. unfold in_bounds, in_lo, in_hi in *.
      repeat split; auto; intros k' v' [].
    + destruct (pop_last ((k1, v1) :: tl')) as [[pre' [kl' vl']]|] eqn:Ep; try discriminate.
      injection Hpop as Hp Hkl Hvl. subst pre kl' vl'.
      destruct Hs as [[Hlo Hk0] Htl].
      destruct (IH (Some (k0 + 1)) pre' kl vl Htl eq_refl) as [Hkl [Hpre [Hk0kl Hin]]].
      unfold in_bounds, in_lo, in_hi in *.
      destruct Hkl as [Hklo Hklhi]. simpl in Hk0kl, Hklo.
      repeat split.
      * destruct lo; simpl in *; auto; lia.
      * exact Hklhi.
      * exact Hlo.
      * simpl; lia.
      * exact Hpre.
      * destruct lo; simpl in *; auto; lia.
      * intros k' v' [Heq | Hin'].
        -- injection Heq as Heq1 Heq2. subst. lia.
        -- apply Hin with v'; exact Hin'.
Qed.

Lemma pop_last_wf_children : forall {V : Type} h lo hi (c0 : node V) kcs pre kl cl,
  wf_children (fun l u sub => wf_node h l u min_keys sub) lo hi c0 kcs ->
  pop_last kcs = Some (pre, (kl, cl)) ->
  in_bounds lo hi kl /\
  wf_children (fun l u sub => wf_node h l u min_keys sub) lo (Some kl) c0 pre /\
  wf_node h (Some kl) hi min_keys cl /\
  (match kcs with [] => True | (k0, _) :: _ => k0 <= kl end).
Proof.
  intros V h lo hi c0 kcs. revert lo c0.
  induction kcs as [|[k1 c1] tl IH]; intros lo c0 pre kl cl Hch Hpop; simpl in Hch.
  - discriminate.
  - destruct tl as [|[k2 c2] tl'].
    + simpl in Hpop. injection Hpop as Hp Hk Hc. subst pre kl cl.
      destruct Hch as [Hk1 [Hc0 Hc1]].
      split; [exact Hk1 | split; [exact Hc0 | split; [exact Hc1 | lia]]].
    + destruct (pop_last ((k2, c2) :: tl')) as [[pre' [kl' cl']]|] eqn:Ep;
        [| change (pop_last ((k1, c1) :: (k2, c2) :: tl')) with
             (match pop_last ((k2, c2) :: tl') with
              | None => None
              | Some (pre, last) => Some ((k1, c1) :: pre, last)
              end) in Hpop; rewrite Ep in Hpop; discriminate].
      change (pop_last ((k1, c1) :: (k2, c2) :: tl')) with
        (match pop_last ((k2, c2) :: tl') with
         | None => None
         | Some (pre, last) => Some ((k1, c1) :: pre, last)
         end) in Hpop.
      rewrite Ep in Hpop. inversion Hpop; subst.
      destruct Hch as [Hk1 [Hc0 Htl]].
      destruct (IH (Some k1) c1 pre' kl cl Htl eq_refl) as [Hkl [Hpre [Hcl Hk2kl]]].
      destruct Htl as [_ [Hc1 _]].
      assert (Hk12 : k1 < k2) by (eapply (wf_node_nonempty_bounds h k1 k2 min_keys c1); [unfold min_keys; lia | exact Hc1]).
      unfold in_bounds, in_lo, in_hi in *.
      destruct Hk1 as [Hk1lo Hk1hi]. destruct Hkl as [Hkllo Hklhi].
      split; [split; [destruct lo; simpl in *; auto; lia | exact Hklhi] |].
      split; [simpl; split; [split; [exact Hk1lo | simpl; lia] | split; [exact Hc0 | exact Hpre]] |].
      split; [exact Hcl | lia].
Qed.

(* Almost-well-formed node: allows key count in [1..4] (for non-root leaf/internal
   immediately after deletion, before parent rebalance) or [0..4] if leaf min=0. *)
Definition almost_wf {V : Type} (h : nat) (lo hi : option Z) (min_cap : nat) (n : node V) : Prop :=
  wf_node h lo hi min_cap n.

Lemma entries_go_app : forall {V : Type} (xs ys : list (Z * node V)),
  (fix go (zs : list (Z * node V)) : list (Z * V) :=
     match zs with
     | [] => []
     | (_, c) :: rest => entries c ++ go rest
     end) (xs ++ ys) =
  (fix go (zs : list (Z * node V)) : list (Z * V) :=
     match zs with
     | [] => []
     | (_, c) :: rest => entries c ++ go rest
     end) xs ++
  (fix go (zs : list (Z * node V)) : list (Z * V) :=
     match zs with
     | [] => []
     | (_, c) :: rest => entries c ++ go rest
     end) ys.
Proof.
  intros V xs ys. induction xs as [|[k c] tl IH]; simpl; auto.
  rewrite IH, app_assoc. reflexivity.
Qed.

Lemma merge_or_borrow_first_correct : forall {V : Type} h lo hi (c0 : node V) k1 c1,
  wf_node h lo (Some k1) 1%nat c0 ->
  (node_keys c0 < min_keys)%nat ->
  wf_node h (Some k1) hi min_keys c1 ->
  in_bounds lo hi k1 ->
  match merge_or_borrow_first c0 k1 c1 with
  | (c0', Some (k1', c1')) =>
      in_bounds lo hi k1' /\
      wf_node h lo (Some k1') min_keys c0' /\
      wf_node h (Some k1') hi min_keys c1' /\
      entries c0' ++ entries c1' = entries c0 ++ entries c1
  | (c0', None) =>
      wf_node h lo hi min_keys c0' /\
      entries c0' = entries c0 ++ entries c1
  end.
Proof.
  intros V h lo hi c0 k1 c1 Hc0 Hlt Hc1 Hk1.
  destruct h as [|h'].
  - destruct c0 as [l0|]; destruct c1 as [l1|]; try contradiction.
    simpl in Hc0, Hc1, Hlt.
    destruct Hc0 as [Hs0 Hlen0]. destruct Hc1 as [Hs1 Hlen1].
    unfold min_keys, max_keys, in_bounds, in_lo, in_hi in *.
    assert (Hl0_eq : length l0 = 1%nat) by lia.
    simpl.
    destruct l1 as [|[ka va] [|[kb vb] tl1]]; simpl in Hlen1; try lia.
    destruct (Nat.leb 3%nat (S (S (length tl1)))) eqn:Eleb.
    + apply Nat.leb_le in Eleb.
      destruct tl1 as [|[kp vp] tl1']; [simpl in Eleb; lia |].
      simpl in *. destruct Hs1 as [[Hka1 Hka2] [[Hkb1 Hkb2] Htl1]].
      unfold in_bounds, in_lo, in_hi in *. simpl in Hka1, Hka2, Hkb1, Hkb2.
      destruct Hk1 as [Hk1lo Hk1hi].
      split.
      * split; [destruct lo; simpl in *; auto; lia | exact Hkb2].
      * split.
        -- split.
           ++ eapply sorted_kvs_app with (mid := ka).
              ** eapply sorted_kvs_weaken_hi; [| exact Hs0]. simpl. lia.
              ** simpl. unfold in_bounds, in_lo, in_hi. split; [split; lia | exact I].
              ** unfold in_bounds, in_lo, in_hi.
                 split; [destruct lo; simpl in *; auto; lia | lia].
           ++ rewrite length_app. unfold min_keys, max_keys. simpl. lia.
        -- split.
           ++ split.
              ** simpl. unfold in_bounds, in_lo, in_hi.
                 destruct Htl1 as [[Hkp1 Hkp2] Htl1'].
                 split; [split; [simpl; lia | exact Hkb2] |].
                 split; [split; [simpl; lia | exact Hkp2] | exact Htl1'].
              ** unfold min_keys, max_keys. simpl in *. lia.
           ++ rewrite <- app_assoc. reflexivity.
    + apply Nat.leb_gt in Eleb.
      assert (Htl1_nil : tl1 = []) by (destruct tl1; auto; simpl in Eleb; lia).
      subst tl1. simpl in *.
      split.
      * split; [eapply sorted_kvs_app; eauto | rewrite length_app; simpl; unfold min_keys, max_keys; lia].
      * reflexivity.
  - destruct c0 as [|c00 kcs0]; destruct c1 as [|c10 kcs1]; try contradiction.
    simpl in Hc0, Hc1, Hlt.
    destruct Hc0 as [Hne0 [Hlen0 Hch0]]. destruct Hc1 as [Hne1 [Hlen1 Hch1]].
    unfold min_keys, max_keys in *.
    assert (Hkcs0_eq : length kcs0 = 1%nat) by lia.
    simpl.
    destruct kcs1 as [|[k1' c1'] rest1]; simpl in Hlen1; try lia.
    destruct (Nat.leb 3%nat (S (length rest1))) eqn:Eleb.
    + apply Nat.leb_le in Eleb.
      destruct rest1 as [|[kp cp] [|[kp2 cp2] rest1']]; [simpl in Eleb; lia | simpl in Eleb; lia |].
      simpl in *. destruct Hch1 as [Hk1' [Hc10 Hrest1]].
      assert (Hk1_lt : k1 < k1') by (eapply (wf_node_nonempty_bounds h' k1 k1' min_keys c10); [unfold min_keys; lia | exact Hc10]).
      destruct kcs0 as [|[ka ca] []]; simpl in Hkcs0_eq; try discriminate.
      simpl in Hch0. destruct Hch0 as [Hka [Hc00 Hca]].
      unfold in_bounds, in_lo, in_hi in Hk1, Hk1', Hka.
      destruct Hk1 as [Hk1lo Hk1hi]. destruct Hk1' as [Hk1'lo Hk1'hi].
      destruct Hka as [Hkalo Hkahi]. simpl in Hkahi, Hk1'lo.
      split.
      * unfold in_bounds, in_lo, in_hi.
        split; [destruct lo; simpl in *; auto; lia | exact Hk1'hi].
      * split.
        -- simpl. split; [lia |].
           split; [unfold min_keys, max_keys; lia |].
           simpl. unfold in_bounds, in_lo, in_hi.
           split; [split; [exact Hkalo | simpl; lia] |].
           split; [exact Hc00 |].
           split; [split; [simpl; lia | simpl; lia] |].
           split; [exact Hca | exact Hc10].
        -- split.
           ++ simpl. split; [simpl in Eleb; lia |].
              split; [unfold min_keys, max_keys; simpl in *; lia | exact Hrest1].
           ++ simpl. rewrite <- !app_assoc. reflexivity.
    + apply Nat.leb_gt in Eleb.
      assert (Hlen_rest1 : length rest1 = 1%nat) by lia.
      destruct rest1 as [|[kr cr] []]; simpl in Hlen_rest1; try discriminate.
      simpl in *.
      destruct kcs0 as [|[ka ca] []]; simpl in Hkcs0_eq; try discriminate.
      simpl in Hch0. destruct Hch0 as [Hka [Hc00 Hca]].
      simpl in Hch1. destruct Hch1 as [Hk1' [Hc10 Hrest1]].
      unfold in_bounds, in_lo, in_hi in Hk1, Hk1', Hka.
      destruct Hk1 as [Hk1lo Hk1hi]. destruct Hk1' as [Hk1'lo Hk1'hi].
      destruct Hka as [Hkalo Hkahi]. simpl in Hkahi, Hk1'lo.
      split.
      * simpl. split; [lia |].
        split; [unfold min_keys, max_keys; lia |].
        simpl. unfold in_bounds, in_lo, in_hi.
        split; [split; [exact Hkalo | destruct hi; simpl in *; auto; lia] |].
        split; [exact Hc00 |].
        split; [split; [simpl; lia | exact Hk1hi] |].
        split; [exact Hca |].
        split; [split; [exact Hk1'lo | exact Hk1'hi] |].
        split; [exact Hc10 | exact Hrest1].
      * simpl. rewrite <- !app_assoc. reflexivity.
Qed.

Lemma merge_or_borrow_left_correct : forall {V : Type} h lo hi (left : node V) ki ci,
  wf_node h lo (Some ki) min_keys left ->
  wf_node h (Some ki) hi 1%nat ci ->
  (node_keys ci < min_keys)%nat ->
  in_bounds lo hi ki ->
  match merge_or_borrow_left left ki ci with
  | (left', Some (ki', ci')) =>
      in_bounds lo hi ki' /\
      wf_node h lo (Some ki') min_keys left' /\
      wf_node h (Some ki') hi min_keys ci' /\
      entries left' ++ entries ci' = entries left ++ entries ci
  | (left', None) =>
      wf_node h lo hi min_keys left' /\
      entries left' = entries left ++ entries ci
  end.
Proof.
  intros V h lo hi left ki ci Hleft Hci Hlt Hki.
  destruct h as [|h'].
  - destruct left as [ll|]; destruct ci as [lr|]; try contradiction.
    simpl in Hleft, Hci, Hlt.
    destruct Hleft as [Hsl Hlenl]. destruct Hci as [Hsr Hlenr].
    unfold min_keys, max_keys in *.
    assert (Hlr_eq : length lr = 1%nat) by lia.
    unfold merge_or_borrow_left.
    destruct (Nat.leb 3%nat (length ll)) eqn:Eleb.
    + apply Nat.leb_le in Eleb.
      assert (Hlen_pos : (1 <= length ll)%nat) by lia.
      destruct (pop_last_length ll Hlen_pos) as [pre [[klast vlast] [Epop Eplen]]].
      rewrite Epop. simpl.
      destruct (pop_last_sorted_kvs lo (Some ki) ll pre klast vlast Hsl Epop)
        as [Hkl [Hpre [Hlokl Hlt_pre]]].
      apply pop_last_app in Epop as Ell_app.
      unfold in_bounds, in_lo, in_hi in Hkl, Hki.
      destruct Hkl as [Hkllo Hklhi]. destruct Hki as [Hkilo Hkihi].
      simpl in Hklhi.
      split.
      * unfold in_bounds, in_lo, in_hi.
        split; [exact Hkllo | destruct hi; simpl in *; auto; lia].
      * split.
        -- split; [exact Hpre | unfold min_keys, max_keys; lia].
        -- split.
           ++ split.
              ** simpl. unfold in_bounds, in_lo, in_hi.
                 split; [split; [simpl; lia | destruct hi; simpl in *; auto; lia] |].
                 eapply sorted_kvs_weaken_lo; [| exact Hsr]. simpl. lia.
              ** unfold min_keys, max_keys. simpl. lia.
           ++ rewrite Ell_app, <- app_assoc. reflexivity.
    + apply Nat.leb_gt in Eleb. simpl.
      assert (Hll_eq : length ll = 2%nat) by lia.
      split.
      * split; [eapply sorted_kvs_app; eauto | rewrite length_app; simpl; unfold min_keys, max_keys; lia].
      * reflexivity.
  - destruct left as [|lc0 lkcs]; destruct ci as [|rc0 rkcs]; try contradiction.
    simpl in Hleft, Hci, Hlt.
    destruct Hleft as [Hnel [Hlenl Hchl]]. destruct Hci as [Hner [Hlenr Hchr]].
    unfold min_keys, max_keys in *.
    assert (Hrkcs_eq : length rkcs = 1%nat) by lia.
    unfold merge_or_borrow_left.
    destruct (Nat.leb 3%nat (length lkcs)) eqn:Eleb.
    + apply Nat.leb_le in Eleb.
      assert (Hlen_pos : (1 <= length lkcs)%nat) by lia.
      destruct (pop_last_length lkcs Hlen_pos) as [pre [[klast clast] [Epop Eplen]]].
      rewrite Epop. simpl.
      destruct (pop_last_wf_children h' lo (Some ki) lc0 lkcs pre klast clast Hchl Epop)
        as [Hkl [Hpre [Hclast _]]].
      apply pop_last_app in Epop as Elkcs_app.
      unfold in_bounds, in_lo, in_hi in Hkl, Hki.
      destruct Hkl as [Hkllo Hklhi]. destruct Hki as [Hkilo Hkihi].
      simpl in Hklhi.
      split.
      * unfold in_bounds, in_lo, in_hi.
        split; [exact Hkllo | destruct hi; simpl in *; auto; lia].
      * split.
        -- simpl.
           assert (Hpre_ne : (1 <= length pre)%nat) by lia.
           split; [exact Hpre_ne | split; [unfold min_keys, max_keys; lia | exact Hpre]].
        -- split.
           ++ simpl. split; [simpl; lia |].
              split; [unfold min_keys, max_keys; simpl; lia |].
              simpl. unfold in_bounds, in_lo, in_hi.
              split; [split; [simpl; lia | exact Hkihi] |].
              split; [exact Hclast | exact Hchr].
           ++ simpl. rewrite Elkcs_app, entries_go_app. simpl.
              rewrite <- !app_assoc. reflexivity.
    + apply Nat.leb_gt in Eleb. simpl.
      assert (Hlkcs_eq : length lkcs = 2%nat) by lia.
      destruct lkcs as [|[ka ca] [|[kb cb] []]]; simpl in Hlkcs_eq; try discriminate.
      simpl in Hchl. destruct Hchl as [Hka [Hlc0 [Hkb [Hca Hcb]]]].
      unfold in_bounds, in_lo, in_hi in Hka, Hkb, Hki.
      destruct Hka as [Hkalo Hkahi]. destruct Hkb as [Hkblo Hkbhi].
      destruct Hki as [Hkilo Hkihi]. simpl in Hkahi, Hkbhi.
      split.
      * simpl. split; [lia |].
        split; [unfold min_keys, max_keys; lia |].
        simpl. unfold in_bounds, in_lo, in_hi.
        split; [split; [exact Hkalo | destruct hi; simpl in *; auto; lia] |].
        split; [exact Hlc0 |].
        split; [split; [exact Hkblo | destruct hi; simpl in *; auto; lia] |].
        split; [exact Hca |].
        split; [split; [simpl; lia | exact Hkihi] |].
        split; [exact Hcb | exact Hchr].
      * simpl. rewrite <- !app_assoc. reflexivity.
Qed.

Lemma delete_rec_correct : forall {V : Type} h lo hi min_cap (n : node V) k,
  wf_node h lo hi min_cap n ->
  (min_cap = O /\ h = O \/ min_cap = 1%nat /\ (1 <= h)%nat \/ min_cap = min_keys) ->
  (match h, delete_rec k n with
   | O, Leaf _ => wf_node O lo hi (if Nat.eqb min_cap O then O else 1%nat) (delete_rec k n)
   | S h', Internal c0' kcs' =>
       (min_cap = min_keys -> (1 <= length kcs')%nat) /\
       (length kcs' <= max_keys)%nat /\
       wf_children (fun l u c => wf_node h' l u min_keys c) lo hi c0' kcs'
   | _, _ => False
   end) /\
  entries (delete_rec k n) = list_delete k (entries n).
Proof.
  intros V h. induction h as [|h' IH]; intros lo hi min_cap n k Hwf Hcap.
  - destruct n as [kvs|]; try contradiction.
    simpl in Hwf. destruct Hwf as [Hs Hlen].
    destruct (list_delete_length k kvs) as [Hld1 Hld2].
    split; simpl.
    + split.
      * apply list_delete_sorted; exact Hs.
      * destruct (Nat.eqb min_cap 0) eqn:Ez.
        -- apply Nat.eqb_eq in Ez. subst. lia.
        -- destruct Hcap as [[H0 _] | [[H1 Hh] | H2]]; subst; simpl in *; try discriminate;
             unfold min_keys, max_keys in *; lia.
    + reflexivity.
  - destruct n as [|c0 kcs]; try contradiction.
    simpl in Hwf. destruct Hwf as [Hne [Hlen Hch]].
    assert (Hcap_sub : (min_keys = O /\ h' = O \/ min_keys = 1%nat /\ (1 <= h')%nat \/ min_keys = min_keys))
      by (right; right; reflexivity).
    assert (Hch_del :
      forall lo0 (c : node V) (xs : list (Z * node V)),
        (1 <= length xs)%nat ->
        wf_children (fun l u sub => wf_node h' l u min_keys sub) lo0 hi c xs ->
        let (c', xs') := delete_children delete_rec k c xs in
        wf_children (fun l u sub => wf_node h' l u min_keys sub) lo0 hi c' xs' /\
        (length xs <= S (length xs') /\ length xs' <= length xs)%nat /\
        entries (Internal c' xs') = list_delete k (entries (Internal c xs))).
    { intros lo0 c xs. revert lo0 c.
      induction xs as [|[k1 c1] rest IHx]; intros lo0 c Hxs Hc; simpl in *.
      - lia.
      - destruct Hc as [Hk1 [Hc Hrest]].
        destruct (Z.ltb k k1) eqn:Elt.
        + apply Z.ltb_lt in Elt.
          assert (Hc' := IH lo0 (Some k1) min_keys c k Hc Hcap_sub).
          destruct Hc' as [Hwfc'_raw Hentc'].
          assert (Hwfc' : wf_node h' lo0 (Some k1) 1%nat (delete_rec k c)).
          { destruct h'; destruct (delete_rec k c); try contradiction; simpl in *; auto.
            destruct Hwfc'_raw as [Hmink [Hmaxlen Hchc]].
            split; [apply Hmink; reflexivity | split; [lia | exact Hchc]]. }
          assert (Hrest_s : sorted_kvs (Some k1) hi
                   ((fix go (ys : list (Z * node V)) : list (Z * V) :=
                       match ys with
                       | [] => []
                       | (_, sub) :: rest0 => entries sub ++ go rest0
                       end) ((k1, c1) :: rest))).
          { simpl. exact (wf_children_tail_sorted h' (Some k1) hi c1 rest Hrest). }
          assert (Hlist_del_app : list_delete k (entries c ++
                   ((fix go (ys : list (Z * node V)) : list (Z * V) :=
                       match ys with
                       | [] => []
                       | (_, sub) :: rest0 => entries sub ++ go rest0
                       end) ((k1, c1) :: rest))) =
                   list_delete k (entries c) ++
                   ((fix go (ys : list (Z * node V)) : list (Z * V) :=
                       match ys with
                       | [] => []
                       | (_, sub) :: rest0 => entries sub ++ go rest0
                       end) ((k1, c1) :: rest))).
          { clear -Hrest_s Elt.
            induction (entries c) as [|[ka va] ta IHa]; simpl in *.
            - destruct ((fix go (ys : list (Z * node V)) : list (Z * V) :=
                           match ys with
                           | [] => []
                           | (_, sub) :: rest0 => entries sub ++ go rest0
                           end) ((k1, c1) :: rest)) as [|[kb vb] tb]; simpl; auto.
              destruct Hrest_s as [[Hlo _] _]. simpl in Hlo.
              assert (Heq : (k =? kb) = false) by (apply Z.eqb_neq; lia).
              assert (Hltb : (k <? kb) = true) by (apply Z.ltb_lt; lia).
              rewrite Heq, Hltb. reflexivity.
            - destruct (Z.eqb k ka); simpl; auto.
              destruct (Z.ltb k ka); simpl; auto.
              rewrite IHa. reflexivity. }
          destruct (Nat.ltb (node_keys (delete_rec k c)) min_keys) eqn:Enk.
          * apply Nat.ltb_lt in Enk.
            destruct rest as [|[k2 c2] rest'].
            -- simpl in Hrest.
               pose proof (merge_or_borrow_first_correct h' lo0 hi (delete_rec k c) k1 c1
                             Hwfc' Enk Hrest Hk1) as Hmb.
               destruct (merge_or_borrow_first (delete_rec k c) k1 c1) as [c0'' [[k1' c1']|]].
               ++ destruct Hmb as [Hk1' [Hc0'' [Hc1' Hent']]].
                  split; [split; [exact Hk1' | split; [exact Hc0'' | exact Hc1']] |].
                  split; [simpl; lia | simpl; rewrite ?app_nil_r in *; rewrite Hent', Hentc', <- Hlist_del_app; reflexivity].
               ++ destruct Hmb as [Hc0'' Hent'].
                  split; [exact Hc0'' | split; [simpl; lia | simpl; rewrite ?app_nil_r in *; rewrite Hent', Hentc', <- Hlist_del_app; reflexivity]].
            -- simpl in Hrest. destruct Hrest as [Hk2 [Hc1 Hrest2]].
               assert (Hk12 : k1 < k2) by (eapply (wf_node_nonempty_bounds h' k1 k2 min_keys c1); [unfold min_keys; lia | exact Hc1]).
               assert (Hk1_b : in_bounds lo0 (Some k2) k1).
               { destruct Hk1 as [Hlo0 _]. split; [exact Hlo0 | exact Hk12]. }
               assert (Hc1_b : wf_node h' (Some k1) (Some k2) min_keys c1) by exact Hc1.
               pose proof (merge_or_borrow_first_correct h' lo0 (Some k2) (delete_rec k c) k1 c1
                             Hwfc' Enk Hc1_b Hk1_b) as Hmb.
               destruct (merge_or_borrow_first (delete_rec k c) k1 c1) as [c0'' [[k1' c1']|]].
               ++ destruct Hmb as [Hk1' [Hc0'' [Hc1' Hent']]].
                  assert (Hk1'2 : k1' < k2) by (eapply (wf_node_nonempty_bounds h' k1' k2 min_keys c1'); [unfold min_keys; lia | exact Hc1']).
                  split.
                  ** split; [destruct Hk1' as [Hlo0 _]; destruct Hk2 as [_ Hhi2]; split; [exact Hlo0 | destruct hi; unfold in_hi in *; simpl in *; auto; lia] |].
                     split; [exact Hc0'' |].
                     split; [destruct Hk2 as [_ Hhi2]; split; [unfold in_lo; lia | exact Hhi2] |].
                     split; [exact Hc1' | exact Hrest2].
                  ** split; [simpl; lia | simpl; rewrite app_assoc, Hent', Hentc', Hlist_del_app, <- !app_assoc; reflexivity].
               ++ destruct Hmb as [Hc0'' Hent'].
                  split.
                  ** split; [destruct Hk1 as [Hlo0 _]; destruct Hk2 as [_ Hhi2]; split; [destruct lo0; unfold in_lo in *; simpl in *; auto; lia | exact Hhi2] |].
                     split; [exact Hc0'' | exact Hrest2].
                  ** split; [simpl; lia | simpl; rewrite Hent', Hentc', Hlist_del_app, <- !app_assoc; reflexivity].
          * apply Nat.ltb_ge in Enk.
            assert (Hwfc_full : wf_node h' lo0 (Some k1) min_keys (delete_rec k c))
              by (eapply wf_node_strengthen_cap; [exact Hwfc' | exact Enk]).
            split; [split; [exact Hk1 | split; [exact Hwfc_full | exact Hrest]] |].
            split; [simpl; lia | simpl; rewrite Hentc', Hlist_del_app; reflexivity].
        + apply Z.ltb_ge in Elt.
          assert (Hc_s : sorted_kvs lo0 (Some k1) (entries c)).
          { eapply wf_node_entries_sorted; eauto. }
          assert (Hlist_del_app : forall ys,
                    list_delete k (entries c ++ ys) = entries c ++ list_delete k ys).
          { intros ys. clear -Hc_s Elt. revert lo0 Hc_s.
            induction (entries c) as [|[ka va] ta IHa]; intros lo0 Hc_s; simpl in *; auto.
            destruct Hc_s as [[_ Hka] Hta]. simpl in Hka.
            assert (Heq : (k =? ka) = false) by (apply Z.eqb_neq; lia).
            assert (Hlt : (k <? ka) = false) by (apply Z.ltb_ge; lia).
            rewrite Heq, Hlt, (IHa (Some (ka + 1)) Hta). reflexivity. }
          destruct rest as [|[k2 c2] rest'].
          * simpl in Hrest.
            assert (Hc1' := IH (Some k1) hi min_keys c1 k Hrest Hcap_sub).
            destruct Hc1' as [Hwfc1'_raw Hentc1'].
            assert (Hwfc1' : wf_node h' (Some k1) hi 1%nat (delete_rec k c1)).
            { destruct h'; destruct (delete_rec k c1); try contradiction; simpl in *; auto.
              destruct Hwfc1'_raw as [Hmink [Hmaxlen Hchc]].
              split; [apply Hmink; reflexivity | split; [lia | exact Hchc]]. }
            destruct (Nat.ltb (node_keys (delete_rec k c1)) min_keys) eqn:Enk.
            -- apply Nat.ltb_lt in Enk.
               pose proof (merge_or_borrow_left_correct h' lo0 hi c k1 (delete_rec k c1)
                             Hc Hwfc1' Enk Hk1) as Hmb.
               destruct (merge_or_borrow_left c k1 (delete_rec k c1)) as [c0' [[k1' c1'']|]].
               ++ destruct Hmb as [Hk1' [Hc0' [Hc1'' Hent']]].
                  split; [split; [exact Hk1' | split; [exact Hc0' | exact Hc1'']] |].
                  split; [simpl; lia | simpl; rewrite ?app_nil_r in *; rewrite Hent', Hentc1', Hlist_del_app; reflexivity].
               ++ destruct Hmb as [Hc0' Hent'].
                  split; [exact Hc0' | split; [simpl; lia | simpl; rewrite ?app_nil_r in *; rewrite Hent', Hentc1', Hlist_del_app; reflexivity]].
            -- apply Nat.ltb_ge in Enk.
               assert (Hwfc1_full : wf_node h' (Some k1) hi min_keys (delete_rec k c1))
                 by (eapply wf_node_strengthen_cap; [exact Hwfc1' | exact Enk]).
               split; [split; [exact Hk1 | split; [exact Hc | exact Hwfc1_full]] |].
               split; [simpl; lia | simpl; rewrite ?app_nil_r in *; rewrite Hentc1', Hlist_del_app; reflexivity].
          * destruct (Z.ltb k k2) eqn:Elt2.
            -- apply Z.ltb_lt in Elt2.
               simpl in Hrest. destruct Hrest as [Hk2 [Hc1 Hrest2]].
               assert (Hc1' := IH (Some k1) (Some k2) min_keys c1 k Hc1 Hcap_sub).
               destruct Hc1' as [Hwfc1'_raw Hentc1'].
               assert (Hwfc1' : wf_node h' (Some k1) (Some k2) 1%nat (delete_rec k c1)).
               { destruct h'; destruct (delete_rec k c1); try contradiction; simpl in *; auto.
                 destruct Hwfc1'_raw as [Hmink [Hmaxlen Hchc]].
                 split; [apply Hmink; reflexivity | split; [lia | exact Hchc]]. }
               assert (Hrest_s : sorted_kvs (Some k2) hi
                        (entries c2 ++ (fix go (ys : list (Z * node V)) : list (Z * V) :=
                                          match ys with
                                          | [] => []
                                          | (_, sub) :: rest0 => entries sub ++ go rest0
                                          end) rest')).
               { exact (wf_children_tail_sorted h' (Some k2) hi c2 rest' Hrest2). }
               assert (Hlist_del_mid : list_delete k (entries c1 ++
                         (entries c2 ++ (fix go (ys : list (Z * node V)) : list (Z * V) :=
                                           match ys with
                                           | [] => []
                                           | (_, sub) :: rest0 => entries sub ++ go rest0
                                           end) rest')) =
                         list_delete k (entries c1) ++
                         (entries c2 ++ (fix go (ys : list (Z * node V)) : list (Z * V) :=
                                           match ys with
                                           | [] => []
                                           | (_, sub) :: rest0 => entries sub ++ go rest0
                                           end) rest')).
               { clear -Hrest_s Elt2.
                 induction (entries c1) as [|[ka va] ta IHa]; simpl in *.
                 - destruct (entries c2 ++ _) as [|[kb vb] tb]; simpl; auto.
                   destruct Hrest_s as [[Hlo _] _]. simpl in Hlo.
                   assert (Heq : (k =? kb) = false) by (apply Z.eqb_neq; lia).
                   assert (Hlt : (k <? kb) = true) by (apply Z.ltb_lt; lia).
                   rewrite Heq, Hlt. reflexivity.
                 - destruct (Z.eqb k ka); simpl; auto.
                   destruct (Z.ltb k ka); simpl; auto.
                   rewrite IHa. reflexivity. }
               destruct (Nat.ltb (node_keys (delete_rec k c1)) min_keys) eqn:Enk.
               ++ apply Nat.ltb_lt in Enk.
                  assert (Hk12 : k1 < k2) by (eapply (wf_node_nonempty_bounds h' k1 k2 min_keys c1); [unfold min_keys; lia | exact Hc1]).
                  assert (Hk1_b : in_bounds lo0 (Some k2) k1).
                  { destruct Hk1 as [Hlo0 _]. split; [exact Hlo0 | exact Hk12]. }
                  pose proof (merge_or_borrow_left_correct h' lo0 (Some k2) c k1 (delete_rec k c1)
                                Hc Hwfc1' Enk Hk1_b) as Hmb.
                  destruct (merge_or_borrow_left c k1 (delete_rec k c1)) as [c0' [[k1' c1'']|]].
                  ** destruct Hmb as [Hk1' [Hc0' [Hc1'' Hent']]].
                     assert (Hk1'2 : k1' < k2) by (eapply (wf_node_nonempty_bounds h' k1' k2 min_keys c1''); [unfold min_keys; lia | exact Hc1'']).
                     split.
                     --- split; [destruct Hk1' as [Hlo0 _]; destruct Hk2 as [_ Hhi2]; split; [exact Hlo0 | destruct hi; unfold in_hi in *; simpl in *; auto; lia] |].
                         split; [exact Hc0' |].
                         split; [destruct Hk2 as [_ Hhi2]; split; [unfold in_lo; lia | exact Hhi2] |].
                         split; [exact Hc1'' | exact Hrest2].
                     --- split; [simpl; lia | simpl; rewrite Hlist_del_app, app_assoc, Hent', Hentc1', Hlist_del_mid, <- !app_assoc; reflexivity].
                  ** destruct Hmb as [Hc0' Hent'].
                     split.
                     --- split; [destruct Hk1 as [Hlo0 _]; destruct Hk2 as [_ Hhi2]; split; [destruct lo0; unfold in_lo in *; simpl in *; auto; lia | exact Hhi2] |].
                         split; [exact Hc0' | exact Hrest2].
                     --- split; [simpl; lia | simpl; rewrite Hlist_del_app, Hent', Hentc1', Hlist_del_mid, <- !app_assoc; reflexivity].
               ++ apply Nat.ltb_ge in Enk.
                  assert (Hwfc1_full : wf_node h' (Some k1) (Some k2) min_keys (delete_rec k c1))
                    by (eapply wf_node_strengthen_cap; [exact Hwfc1' | exact Enk]).
                  split.
                  ** split; [exact Hk1 | split; [exact Hc | split; [exact Hk2 | split; [exact Hwfc1_full | exact Hrest2]]]].
                  ** split; [simpl; lia | simpl; rewrite Hlist_del_app, Hentc1', Hlist_del_mid; reflexivity].
            -- assert (Hrest_len : (1 <= length ((k2, c2) :: rest'))%nat) by (simpl; lia).
               specialize (IHx (Some k1) c1 Hrest_len Hrest).
               destruct (delete_children delete_rec k c1 ((k2, c2) :: rest')) as [c1' rest''].
               destruct IHx as [Hch' [Hlen' Hent']].
               split; [split; [exact Hk1 | split; [exact Hc | exact Hch']] |].
               split; [simpl in *; lia | simpl; rewrite Hlist_del_app, Hent'; reflexivity]. }
    specialize (Hch_del lo c0 kcs Hne Hch).
    rewrite delete_rec_internal_eq.
    destruct (delete_children delete_rec k c0 kcs) as [c0' kcs'].
    destruct Hch_del as [Hch' [Hlen' Hent']].
    split; [| exact Hent'].
    split; [intros Hmk; subst min_cap; unfold min_keys in *; lia |].
    split; [unfold max_keys in *; lia | exact Hch'].
Qed.

Theorem delete_wf : forall {V : Type} (n : node V) k,
  wf_root n -> wf_root (delete k n).
Proof.
  intros V n k [h Hwf].
  unfold delete.
  destruct n.
  - destruct Hwf as [Hh Hwf]. subst h.
    pose proof (delete_rec_correct O None None O (Leaf l) k Hwf ltac:(left; split; reflexivity))
      as [Hres _].
    exists O. destruct (delete_rec k (Leaf l)); try contradiction.
    simpl in Hres. split; [reflexivity | exact Hres].
  - destruct h as [|h']; try contradiction.
    pose proof (delete_rec_correct (S h') None None 1%nat (Internal n l) k Hwf ltac:(right; left; split; [reflexivity | lia]))
      as [Hres _].
    destruct (delete_rec k (Internal n l)) as [|c0' kcs'] eqn:Ed.
    + contradiction.
    + destruct Hres as [_ [Hmaxlen Hch]].
      destruct kcs' as [|p rest].
      * simpl in Hch.
        exists h'. destruct h'; destruct c0'; try contradiction.
        -- split; [reflexivity |].
           simpl in Hch. destruct Hch as [Hs Hlen].
           simpl. unfold min_keys, max_keys in *. split; [exact Hs | lia].
        -- simpl in Hch. destruct Hch as [Hne [Hlen Hch']].
           simpl. unfold min_keys, max_keys in *. repeat split; auto; lia.
      * exists (S h'). simpl. split; [simpl; lia | split; [simpl in *; lia | exact Hch]].
Qed.

Theorem delete_map : forall {V : Type} (n : node V) k,
  wf_root n -> map_eq (to_map (delete k n)) (map_remove k (to_map n)).
Proof.
  intros V n k [h Hwf] x.
  unfold delete, to_map, map_remove.
  assert (Hs : sorted_kvs None None (entries n)).
  { destruct n; [destruct Hwf as [_ Hwf] |]; eapply wf_node_entries_sorted; eauto. }
  assert (Hent : entries (match delete_rec k n with
                          | Internal c0 [] => c0
                          | other => other
                          end) = list_delete k (entries n)).
  { destruct n.
    - simpl. reflexivity.
    - destruct h as [|h']; try contradiction.
      pose proof (delete_rec_correct (S h') None None 1%nat (Internal n l) k Hwf ltac:(right; left; split; [reflexivity | lia]))
        as [_ Hent].
      destruct (delete_rec k (Internal n l)) as [|c0' [|p rest]]; simpl in *;
        try rewrite app_nil_r in Hent; exact Hent. }
  rewrite Hent.
  eapply list_delete_lookup; eauto.
Qed.
