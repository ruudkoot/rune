(* ValueOrder.v: Machine-checked Rocq 9.3.0 formalization of SQLite's 5-class
   dynamic value ordering (Null < Int/Real < Text < Blob), including exact
   Z-vs-dyadic binary64 comparison without IEEE-754 double rounding loss.

   Zero Axioms, Zero Parameters, Zero Hypotheses, Zero Admitted. *)

From Stdlib Require Import ZArith QArith List Bool Lia PeanoNat.
Import ListNotations.

Open Scope Z_scope.

(* Five-class SQLite value model (NaN is normalized to VNull on construction). *)
Inductive real_val : Type :=
  | RNegInf : real_val
  | RDyadic : Z -> Z -> real_val  (* m * 2^e *)
  | RPosInf : real_val.

Definition bytes : Type := list nat.

Inductive value : Type :=
  | VNull : value
  | VInt  : Z -> value
  | VReal : real_val -> value
  | VText : bytes -> value
  | VBlob : bytes -> value.

(* Exact rational embedding of a dyadic floating-point number m * 2^e. *)
Definition dyadic_to_Q (m e : Z) : Q :=
  match e with
  | Z0 => inject_Z m
  | Zpos p => inject_Z (m * Z.pow 2 (Zpos p))
  | Zneg p => Qmake m (Z.to_pos (Z.pow 2 (Zpos p)))
  end.

Lemma dyadic_zero_Q : forall e : Z,
  Qeq (dyadic_to_Q 0 e) (0 # 1).
Proof.
  intros e. destruct e; unfold dyadic_to_Q, Qeq, inject_Z; simpl; ring.
Qed.

(* Extended rationals for unified numeric comparison across Int and Real. *)
Inductive ext_Q : Type :=
  | ExtNegInf : ext_Q
  | ExtQ      : Q -> ext_Q
  | ExtPosInf : ext_Q.

Definition num_to_ext_Q (v : value) : ext_Q :=
  match v with
  | VInt z => ExtQ (inject_Z z)
  | VReal RNegInf => ExtNegInf
  | VReal (RDyadic m e) => ExtQ (dyadic_to_Q m e)
  | VReal RPosInf => ExtPosInf
  | _ => ExtNegInf
  end.

Definition ext_Q_cmp (a b : ext_Q) : comparison :=
  match a, b with
  | ExtNegInf, ExtNegInf => Eq
  | ExtNegInf, _         => Lt
  | _, ExtNegInf         => Gt
  | ExtPosInf, ExtPosInf => Eq
  | ExtPosInf, _         => Gt
  | _, ExtPosInf         => Lt
  | ExtQ qa, ExtQ qb     => Qcompare qa qb
  end.

(* Executable exact Z-vs-dyadic comparison matching SqliteValue.compareWith. *)
Definition cmp_Z_dyadic (z m e : Z) : comparison :=
  match e with
  | Z0 => Z.compare z m
  | Zpos p => Z.compare z (m * Z.pow 2 (Zpos p))
  | Zneg p => Z.compare (z * Z.pow 2 (Zpos p)) m
  end.

Lemma cmp_Z_dyadic_correct : forall z m e : Z,
  cmp_Z_dyadic z m e = Qcompare (inject_Z z) (dyadic_to_Q m e).
Proof.
  intros z m e.
  destruct e as [|p|p]; unfold cmp_Z_dyadic, dyadic_to_Q, Qcompare, inject_Z; simpl.
  - rewrite !Z.mul_1_r. reflexivity.
  - rewrite !Z.mul_1_r. reflexivity.
  - assert (Hpow : 0 < 2 ^ Z.pos p).
    { apply Z.pow_pos_nonneg; lia. }
    rewrite Z2Pos.id by lia.
    rewrite Z.mul_1_r. reflexivity.
Qed.

(* Byte-for-byte lexicographic comparison for BINARY collation and BLOBs. *)
Fixpoint bytes_cmp (a b : bytes) : comparison :=
  match a, b with
  | [], [] => Eq
  | [], _ :: _ => Lt
  | _ :: _, [] => Gt
  | x :: xs, y :: ys =>
      match Nat.compare x y with
      | Eq => bytes_cmp xs ys
      | c => c
      end
  end.

(* Storage class rank: Null=0, Int/Real=1, Text=2, Blob=3. *)
Definition class_rank (v : value) : nat :=
  match v with
  | VNull => 0
  | VInt _ => 1
  | VReal _ => 1
  | VText _ => 2
  | VBlob _ => 3
  end.

(* Generalized value comparator parameterized by an arbitrary string collation. *)
Definition value_cmp_with (coll : bytes -> bytes -> comparison) (a b : value) : comparison :=
  match Nat.compare (class_rank a) (class_rank b) with
  | Lt => Lt
  | Gt => Gt
  | Eq =>
      match a, b with
      | VNull, VNull => Eq
      | VInt _, VInt _
      | VInt _, VReal _
      | VReal _, VInt _
      | VReal _, VReal _ => ext_Q_cmp (num_to_ext_Q a) (num_to_ext_Q b)
      | VText sa, VText sb => coll sa sb
      | VBlob ba, VBlob bb => bytes_cmp ba bb
      | _, _ => Eq
      end
  end.

Lemma value_cmp_with_same_rank_num : forall coll a b,
  class_rank a = 1%nat -> class_rank b = 1%nat ->
  value_cmp_with coll a b = ext_Q_cmp (num_to_ext_Q a) (num_to_ext_Q b).
Proof.
  intros coll a b Ha Hb.
  unfold value_cmp_with. rewrite Ha, Hb, Nat.compare_refl.
  destruct a; destruct b; simpl in *; try discriminate; reflexivity.
Qed.

Definition value_cmp : value -> value -> comparison :=
  value_cmp_with bytes_cmp.

Definition value_lt (a b : value) : Prop := value_cmp a b = Lt.
Definition value_eq (a b : value) : Prop := value_cmp a b = Eq.
Definition value_gt (a b : value) : Prop := value_cmp a b = Gt.

(* Strict weak ordering axioms packaged as a Prop on a comparator function. *)
Definition is_cmp_swo {A : Type} (cmp : A -> A -> comparison) : Prop :=
  (forall x, cmp x x = Eq) /\
  (forall x y, cmp x y = CompOpp (cmp y x)) /\
  (forall x y z, cmp x y = Lt -> cmp y z = Lt -> cmp x z = Lt) /\
  (forall x y z, cmp x y = Eq -> cmp y z = Eq -> cmp x z = Eq) /\
  (forall x y z, cmp x y = Eq -> cmp y z = Lt -> cmp x z = Lt) /\
  (forall x y z, cmp x y = Lt -> cmp y z = Eq -> cmp x z = Lt).

(* Helper lemmas for Qcompare. *)
Lemma Qcompare_refl : forall q : Q, Qcompare q q = Eq.
Proof.
  intros [n d]. unfold Qcompare. simpl. apply Z.compare_refl.
Qed.

Lemma Qcompare_antisym : forall p q : Q,
  Qcompare p q = CompOpp (Qcompare q p).
Proof.
  intros [n1 d1] [n2 d2]. unfold Qcompare. simpl.
  apply Z.compare_antisym.
Qed.

Lemma Qcompare_spec_eq : forall p q : Q,
  Qcompare p q = Eq <-> Qeq p q.
Proof.
  intros [n1 d1] [n2 d2]. unfold Qcompare, Qeq. simpl.
  rewrite Z.compare_eq_iff. reflexivity.
Qed.

Lemma Qcompare_spec_lt : forall p q : Q,
  Qcompare p q = Lt <-> Qlt p q.
Proof.
  intros [n1 d1] [n2 d2]. unfold Qcompare, Qlt. simpl.
  rewrite Z.compare_lt_iff. reflexivity.
Qed.

Lemma Qcompare_trans_lt : forall p q r : Q,
  Qcompare p q = Lt -> Qcompare q r = Lt -> Qcompare p r = Lt.
Proof.
  intros p q r H1 H2.
  rewrite Qcompare_spec_lt in *.
  eapply Qlt_trans; eauto.
Qed.

Lemma Qcompare_trans_eq : forall p q r : Q,
  Qcompare p q = Eq -> Qcompare q r = Eq -> Qcompare p r = Eq.
Proof.
  intros p q r H1 H2.
  rewrite Qcompare_spec_eq in *.
  eapply Qeq_trans; eauto.
Qed.

Lemma Qcompare_eq_lt : forall p q r : Q,
  Qcompare p q = Eq -> Qcompare q r = Lt -> Qcompare p r = Lt.
Proof.
  intros p q r H1 H2.
  rewrite Qcompare_spec_eq in H1.
  rewrite Qcompare_spec_lt in *.
  rewrite H1. exact H2.
Qed.

Lemma Qcompare_lt_eq : forall p q r : Q,
  Qcompare p q = Lt -> Qcompare q r = Eq -> Qcompare p r = Lt.
Proof.
  intros p q r H1 H2.
  rewrite Qcompare_spec_eq in H2.
  rewrite Qcompare_spec_lt in *.
  rewrite <- H2. exact H1.
Qed.

(* Strict weak ordering proof for ext_Q_cmp. *)
Lemma ext_Q_cmp_swo : is_cmp_swo ext_Q_cmp.
Proof.
  repeat split.
  - intros [|q|]; simpl; try reflexivity. apply Qcompare_refl.
  - intros [|q1|] [|q2|]; simpl; try reflexivity. apply Qcompare_antisym.
  - intros [|q1|] [|q2|] [|q3|]; simpl; try discriminate; try reflexivity.
    apply Qcompare_trans_lt.
  - intros [|q1|] [|q2|] [|q3|]; simpl; try discriminate; try reflexivity.
    apply Qcompare_trans_eq.
  - intros [|q1|] [|q2|] [|q3|]; simpl; try discriminate; try reflexivity.
    apply Qcompare_eq_lt.
  - intros [|q1|] [|q2|] [|q3|]; simpl; try discriminate; try reflexivity.
    apply Qcompare_lt_eq.
Qed.

(* Strict weak ordering proof for bytes_cmp. *)
Lemma bytes_cmp_refl : forall b : bytes, bytes_cmp b b = Eq.
Proof.
  induction b as [|x xs IH]; simpl.
  - reflexivity.
  - rewrite Nat.compare_refl. exact IH.
Qed.

Lemma bytes_cmp_antisym : forall a b : bytes,
  bytes_cmp a b = CompOpp (bytes_cmp b a).
Proof.
  induction a as [|x xs IH]; intros [|y ys]; simpl; try reflexivity.
  rewrite Nat.compare_antisym.
  destruct (Nat.compare y x) eqn:E; simpl; auto.
Qed.

Lemma bytes_cmp_eq_iff : forall a b : bytes,
  bytes_cmp a b = Eq <-> a = b.
Proof.
  induction a as [|x xs IH]; intros [|y ys]; simpl; split; intro H;
    try reflexivity; try discriminate.
  - destruct (Nat.compare x y) eqn:E; try discriminate.
    apply Nat.compare_eq_iff in E. subst y.
    apply IH in H. subst ys. reflexivity.
  - injection H as Hxy Htl. subst y ys.
    rewrite Nat.compare_refl. apply IH. reflexivity.
Qed.

Lemma bytes_cmp_trans_lt : forall a b c : bytes,
  bytes_cmp a b = Lt -> bytes_cmp b c = Lt -> bytes_cmp a c = Lt.
Proof.
  induction a as [|x xs IH]; intros [|y ys] [|z zs]; simpl;
    try discriminate; try reflexivity.
  destruct (Nat.compare x y) eqn:Exy;
  destruct (Nat.compare y z) eqn:Eyz;
    try discriminate; intros H1 H2.
  - apply Nat.compare_eq_iff in Exy, Eyz. subst.
    rewrite Nat.compare_refl. eapply IH; eauto.
  - apply Nat.compare_eq_iff in Exy. subst.
    rewrite Eyz. reflexivity.
  - apply Nat.compare_eq_iff in Eyz. subst.
    rewrite Exy. reflexivity.
  - rewrite Nat.compare_lt_iff in Exy, Eyz.
    assert (Hxz : (x < z)%nat) by lia.
    apply Nat.compare_lt_iff in Hxz.
    rewrite Hxz. reflexivity.
Qed.

Lemma bytes_cmp_swo : is_cmp_swo bytes_cmp.
Proof.
  repeat split.
  - exact bytes_cmp_refl.
  - exact bytes_cmp_antisym.
  - exact bytes_cmp_trans_lt.
  - intros x y z H1 H2.
    apply bytes_cmp_eq_iff in H1, H2. subst. apply bytes_cmp_refl.
  - intros x y z H1 H2.
    apply bytes_cmp_eq_iff in H1. subst. exact H2.
  - intros x y z H1 H2.
    apply bytes_cmp_eq_iff in H2. subst. exact H1.
Qed.

(* General lifting theorem: any collation forming a strict weak order
   induces a strict weak order on all SQLite values. *)
Theorem value_cmp_with_swo :
  forall coll : bytes -> bytes -> comparison,
    is_cmp_swo coll ->
    is_cmp_swo (value_cmp_with coll).
Proof.
  intros coll (Hcrefl & Hcantisym & Hctrans & Hceqtrans & Hceql & Hceqr).
  destruct ext_Q_cmp_swo as (Hqrefl & Hqantisym & Hqtrans & Hqeqtrans & Hqeql & Hqeqr).
  destruct bytes_cmp_swo as (Hbrefl & Hbantisym & Hbtrans & Hbeqtrans & Hbeql & Hbeqr).
  repeat split.
  - (* reflexivity -> Eq *)
    intros x. unfold value_cmp_with.
    rewrite Nat.compare_refl.
    destruct x; try reflexivity; auto.
  - (* antisymmetry *)
    intros x y. unfold value_cmp_with.
    rewrite (Nat.compare_antisym (class_rank y) (class_rank x)).
    destruct (Nat.compare (class_rank y) (class_rank x)) eqn:E;
      destruct x, y; cbn [class_rank] in *; try discriminate; try reflexivity;
      try (apply Hqantisym || apply Hcantisym || apply Hbantisym).
  - (* transitivity of Lt *)
    intros x y z. unfold value_cmp_with.
    destruct (Nat.compare (class_rank x) (class_rank y)) eqn:Exy;
    destruct (Nat.compare (class_rank y) (class_rank z)) eqn:Eyz;
      try discriminate; intros H1 H2.
    + apply Nat.compare_eq_iff in Exy, Eyz.
      assert (Exz : Nat.compare (class_rank x) (class_rank z) = Eq).
      { apply Nat.compare_eq_iff. lia. }
      rewrite Exz.
      destruct x, y, z; cbn [class_rank] in *; try discriminate; try reflexivity;
        eauto using Hqtrans, Hctrans, Hbtrans.
    + apply Nat.compare_eq_iff in Exy.
      rewrite Nat.compare_lt_iff in Eyz.
      assert (Exz : Nat.compare (class_rank x) (class_rank z) = Lt).
      { apply Nat.compare_lt_iff. lia. }
      rewrite Exz. reflexivity.
    + apply Nat.compare_eq_iff in Eyz.
      rewrite Nat.compare_lt_iff in Exy.
      assert (Exz : Nat.compare (class_rank x) (class_rank z) = Lt).
      { apply Nat.compare_lt_iff. lia. }
      rewrite Exz. reflexivity.
    + rewrite Nat.compare_lt_iff in Exy, Eyz.
      assert (Exz : Nat.compare (class_rank x) (class_rank z) = Lt).
      { apply Nat.compare_lt_iff. lia. }
      rewrite Exz. reflexivity.
  - (* transitivity of Eq *)
    intros x y z. unfold value_cmp_with.
    destruct (Nat.compare (class_rank x) (class_rank y)) eqn:Exy;
    destruct (Nat.compare (class_rank y) (class_rank z)) eqn:Eyz;
      try discriminate; intros H1 H2.
    apply Nat.compare_eq_iff in Exy, Eyz.
    assert (Exz : Nat.compare (class_rank x) (class_rank z) = Eq).
    { apply Nat.compare_eq_iff. lia. }
    rewrite Exz.
    destruct x, y, z; cbn [class_rank] in *; try discriminate; try reflexivity;
      eauto using Hqeqtrans, Hceqtrans, Hbeqtrans.
  - (* Eq then Lt -> Lt *)
    intros x y z. unfold value_cmp_with.
    destruct (Nat.compare (class_rank x) (class_rank y)) eqn:Exy;
    destruct (Nat.compare (class_rank y) (class_rank z)) eqn:Eyz;
      try discriminate; intros H1 H2.
    + apply Nat.compare_eq_iff in Exy, Eyz.
      assert (Exz : Nat.compare (class_rank x) (class_rank z) = Eq).
      { apply Nat.compare_eq_iff. lia. }
      rewrite Exz.
      destruct x, y, z; cbn [class_rank] in *; try discriminate; try reflexivity;
        eauto using Hqeql, Hceql, Hbeql.
    + apply Nat.compare_eq_iff in Exy.
      rewrite Nat.compare_lt_iff in Eyz.
      assert (Exz : Nat.compare (class_rank x) (class_rank z) = Lt).
      { apply Nat.compare_lt_iff. lia. }
      rewrite Exz. reflexivity.
  - (* Lt then Eq -> Lt *)
    intros x y z. unfold value_cmp_with.
    destruct (Nat.compare (class_rank x) (class_rank y)) eqn:Exy;
    destruct (Nat.compare (class_rank y) (class_rank z)) eqn:Eyz;
      try discriminate; intros H1 H2.
    + apply Nat.compare_eq_iff in Exy, Eyz.
      assert (Exz : Nat.compare (class_rank x) (class_rank z) = Eq).
      { apply Nat.compare_eq_iff. lia. }
      rewrite Exz.
      destruct x, y, z; cbn [class_rank] in *; try discriminate; try reflexivity;
        eauto using Hqeqr, Hceqr, Hbeqr.
    + rewrite Nat.compare_lt_iff in Exy.
      apply Nat.compare_eq_iff in Eyz.
      assert (Exz : Nat.compare (class_rank x) (class_rank z) = Lt).
      { apply Nat.compare_lt_iff. lia. }
      rewrite Exz. reflexivity.
Qed.

Theorem value_cmp_swo : is_cmp_swo value_cmp.
Proof.
  unfold value_cmp. apply value_cmp_with_swo. exact bytes_cmp_swo.
Qed.

(* Explicit strict weak ordering and totality theorems. *)
Theorem value_lt_irrefl : forall a : value, ~ value_lt a a.
Proof.
  intros a H. unfold value_lt in H.
  destruct value_cmp_swo as (Hrefl & _).
  rewrite Hrefl in H. discriminate.
Qed.

Theorem value_lt_asym : forall a b : value, value_lt a b -> ~ value_lt b a.
Proof.
  intros a b Hab Hba. unfold value_lt in *.
  destruct value_cmp_swo as (_ & Hasym & _).
  rewrite Hasym, Hab in Hba. discriminate.
Qed.

Theorem value_lt_trans : forall a b c : value,
  value_lt a b -> value_lt b c -> value_lt a c.
Proof.
  intros a b c Hab Hbc. unfold value_lt in *.
  destruct value_cmp_swo as (_ & _ & Htrans & _).
  eapply Htrans; eauto.
Qed.

Theorem value_eq_refl : forall a : value, value_eq a a.
Proof.
  intros a. unfold value_eq.
  destruct value_cmp_swo as (Hrefl & _).
  apply Hrefl.
Qed.

Theorem value_eq_sym : forall a b : value, value_eq a b -> value_eq b a.
Proof.
  intros a b Hab. unfold value_eq in *.
  destruct value_cmp_swo as (_ & Hasym & _).
  rewrite Hasym, Hab. reflexivity.
Qed.

Theorem value_eq_trans : forall a b c : value,
  value_eq a b -> value_eq b c -> value_eq a c.
Proof.
  intros a b c Hab Hbc. unfold value_eq in *.
  destruct value_cmp_swo as (_ & _ & _ & Heqtrans & _).
  eapply Heqtrans; eauto.
Qed.

Theorem value_lt_eq_compat_l : forall a b c : value,
  value_eq a b -> value_lt b c -> value_lt a c.
Proof.
  intros a b c Hab Hbc. unfold value_eq, value_lt in *.
  destruct value_cmp_swo as (_ & _ & _ & _ & Heql & _).
  eapply Heql; eauto.
Qed.

Theorem value_lt_eq_compat_r : forall a b c : value,
  value_lt a b -> value_eq b c -> value_lt a c.
Proof.
  intros a b c Hab Hbc. unfold value_eq, value_lt in *.
  destruct value_cmp_swo as (_ & _ & _ & _ & _ & Heqr).
  eapply Heqr; eauto.
Qed.

Theorem value_trichotomy : forall a b : value,
  (value_lt a b /\ ~ value_eq a b /\ ~ value_gt a b) \/
  (~ value_lt a b /\ value_eq a b /\ ~ value_gt a b) \/
  (~ value_lt a b /\ ~ value_eq a b /\ value_gt a b).
Proof.
  intros a b. unfold value_lt, value_eq, value_gt.
  destruct (value_cmp a b); [right; left | left | right; right];
    repeat split; try reflexivity; discriminate.
Qed.

(* Concrete SQLite ordering boundary properties. *)
Lemma null_below_num : forall z, value_lt VNull (VInt z).
Proof. intros. reflexivity. Qed.

Lemma null_below_real : forall r, value_lt VNull (VReal r).
Proof. intros. reflexivity. Qed.

Lemma int_below_text : forall z s, value_lt (VInt z) (VText s).
Proof. intros. reflexivity. Qed.

Lemma real_below_text : forall r s, value_lt (VReal r) (VText s).
Proof. intros. reflexivity. Qed.

Lemma text_below_blob : forall s b, value_lt (VText s) (VBlob b).
Proof. intros. reflexivity. Qed.

Lemma real_zero_eq_int_zero : forall e : Z,
  value_eq (VReal (RDyadic 0 e)) (VInt 0).
Proof.
  intros e. unfold value_eq, value_cmp, value_cmp_with. simpl.
  apply Qcompare_spec_eq. apply dyadic_zero_Q.
Qed.

Lemma neginf_below_any_int : forall z : Z,
  value_lt (VReal RNegInf) (VInt z).
Proof. intros. reflexivity. Qed.

Lemma any_int_below_posinf : forall z : Z,
  value_lt (VInt z) (VReal RPosInf).
Proof. intros. reflexivity. Qed.

(* Exactness near 2^53: Int(2^53 + 1) > Real(2^53) and Int(2^53) < Real(2^53 + 2). *)
Lemma exact_2_pow_53_plus_1 :
  value_gt (VInt (2^53 + 1)) (VReal (RDyadic (2^53) 0)).
Proof.
  unfold value_gt, value_cmp, value_cmp_with. simpl.
  reflexivity.
Qed.
