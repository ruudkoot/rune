(* CrashRecovery.v: Machine-checked Rocq 9.3.0 formalization of SQLite crash
   recovery under a volatile-cache / durable-sector / torn-sector disk model
   for both protocols:
   (a) Rollback Journal (pre-image logging, fsync barrier, hot-journal recovery)
   (b) Write-Ahead Log (cumulative checksummed frames, commit frame fsync,
       checkpoint & recovery)

   Proves Atomicity, Durability, and Idempotence for both protocols.
   Zero Axioms, Zero Parameters, Zero Hypotheses, Zero Admitted. *)

From Stdlib Require Import ZArith List Bool Lia PeanoNat.
Import ListNotations.

Open Scope Z_scope.

(* ----------------------------------------------------------------------- *)
(* 1. Sector-level volatile/durable disk model with torn-sector crashes    *)
(* ----------------------------------------------------------------------- *)

Definition pgno : Type := nat.
Definition sector : Type := Z.
Definition page : Type := (sector * sector)%type.
Definition disk : Type := pgno -> page.

Definition db_eq (d1 d2 : disk) : Prop :=
  forall p : pgno, d1 p = d2 p.

Lemma db_eq_refl : forall d, db_eq d d.
Proof. intros d p. reflexivity. Qed.

Lemma db_eq_sym : forall d1 d2, db_eq d1 d2 -> db_eq d2 d1.
Proof. intros d1 d2 H p. symmetry. apply H. Qed.

Lemma db_eq_trans : forall d1 d2 d3, db_eq d1 d2 -> db_eq d2 d3 -> db_eq d1 d3.
Proof. intros d1 d2 d3 H12 H23 p. rewrite H12. apply H23. Qed.

Definition write_page (p : pgno) (v : page) (d : disk) : disk :=
  fun q => if Nat.eqb q p then v else d q.

Definition write_sector (p : pgno) (hi : bool) (s : sector) (d : disk) : disk :=
  fun q =>
    if Nat.eqb q p then
      let (s0, s1) := d q in
      if hi then (s0, s) else (s, s1)
    else d q.

Fixpoint apply_writes (ws : list (pgno * page)) (d : disk) : disk :=
  match ws with
  | [] => d
  | (p, v) :: rest => write_page p v (apply_writes rest d)
  end.

Fixpoint apply_sector_writes (sws : list (pgno * bool * sector)) (d : disk) : disk :=
  match sws with
  | [] => d
  | (p, hi, s) :: rest => write_sector p hi s (apply_sector_writes rest d)
  end.

Definition page_writes_to_sectors (ws : list (pgno * page)) : list (pgno * bool * sector) :=
  flat_map (fun pv => let '(p, (s0, s1)) := pv in [(p, false, s0); (p, true, s1)]) ws.

Lemma write_page_sectors : forall p s0 s1 d,
  db_eq (write_sector p false s0 (write_sector p true s1 d))
        (write_page p (s0, s1) d).
Proof.
  intros p s0 s1 d q. unfold write_sector, write_page.
  destruct (Nat.eqb q p); [destruct (d q); reflexivity | reflexivity].
Qed.

Lemma apply_page_writes_sectors : forall ws d,
  db_eq (apply_sector_writes (page_writes_to_sectors ws) d)
        (apply_writes ws d).
Proof.
  induction ws as [|[p [s0 s1]] rest IH]; intros d q; simpl.
  - reflexivity.
  - unfold write_sector, write_page.
    destruct (Nat.eqb q p) eqn:E.
    + apply Nat.eqb_eq in E. subst q.
      destruct (apply_sector_writes (page_writes_to_sectors rest) d p); reflexivity.
    + exact (IH d q).
Qed.

Lemma apply_writes_preserves_outside : forall ws d q,
  ~ In q (map fst ws) -> apply_writes ws d q = d q.
Proof.
  induction ws as [|[p v] rest IH]; intros d q Hnotin; simpl in *; auto.
  unfold write_page. destruct (Nat.eqb q p) eqn:E.
  - apply Nat.eqb_eq in E. exfalso. apply Hnotin. left. symmetry. exact E.
  - apply IH. intro Hin. apply Hnotin. right. exact Hin.
Qed.

(* Clean pre-image restoration lemma *)
Lemma apply_writes_preimages_exact : forall ws d1 d2,
  (forall q, ~ In q (map fst ws) -> d2 q = d1 q) ->
  db_eq (apply_writes (map (fun pv : pgno * page => (fst pv, d1 (fst pv))) ws) d2) d1.
Proof.
  intros ws d1 d2 Hout q.
  destruct (in_dec Nat.eq_dec q (map fst ws)) as [Hin | Hnin].
  - clear Hout. revert Hin. induction ws as [|[p v] rest IH]; intros Hin; simpl in *.
    + contradiction.
    + unfold write_page. destruct (Nat.eqb q p) eqn:E.
      * apply Nat.eqb_eq in E. subst q. reflexivity.
      * apply Nat.eqb_neq in E. destruct Hin as [Heq | Hin']; [subst; contradiction |].
        apply IH; exact Hin'.
  - rewrite apply_writes_preserves_outside.
    + apply Hout; exact Hnin.
    + rewrite map_map. simpl.
      replace (map (fun x : pgno * page => fst x) ws) with (map fst ws)
        by (clear; induction ws; simpl; [reflexivity | f_equal; auto]).
      exact Hnin.
Qed.

Record buf_disk : Type := mk_buf_disk {
  bd_durable  : disk;
  bd_volatile : list (pgno * bool * sector)
}.

Definition bd_sync (bd : buf_disk) : buf_disk :=
  mk_buf_disk (apply_sector_writes (bd_volatile bd) (bd_durable bd)) [].

Record disk_crash_oracle : Type := mk_disk_crash_oracle {
  dco_keep : nat -> bool;
  dco_tear : option (pgno * bool * sector)
}.

Fixpoint filter_volatile (keep : nat -> bool) (idx : nat)
  (sws : list (pgno * bool * sector)) : list (pgno * bool * sector) :=
  match sws with
  | [] => []
  | w :: rest =>
      if keep idx then w :: filter_volatile keep (S idx) rest
      else filter_volatile keep (S idx) rest
  end.

Definition crash_buf_disk (o : disk_crash_oracle) (bd : buf_disk) : buf_disk :=
  match bd_volatile bd with
  | [] => mk_buf_disk (bd_durable bd) []
  | _ :: _ =>
      let flushed := apply_sector_writes (filter_volatile (dco_keep o) O (bd_volatile bd)) (bd_durable bd) in
      let after_tear :=
        match dco_tear o with
        | None => flushed
        | Some (p, hi, s) => write_sector p hi s flushed
        end in
      mk_buf_disk after_tear []
  end.

(* ----------------------------------------------------------------------- *)
(* 2. Protocol (a): Rollback Journal + Hot-Journal Recovery                *)
(* ----------------------------------------------------------------------- *)

Inductive rj_phase : Type :=
  | RJ_Idle
  | RJ_JournalWriting
  | RJ_JournalSynced
  | RJ_DbWriting
  | RJ_DbSynced
  | RJ_Unlinking
  | RJ_Committed.

Record rj_state : Type := mk_rj_state {
  rj_old      : disk;
  rj_ws       : list (pgno * page);
  rj_db       : buf_disk;
  rj_jr_dur   : option (list (pgno * page) * bool);
  rj_jr_vol   : option (list (pgno * page) * bool);
  rj_ph       : rj_phase
}.

Definition rj_new (s : rj_state) : disk :=
  apply_writes (rj_ws s) (rj_old s).

Definition rj_preimages (ws : list (pgno * page)) (d : disk) : list (pgno * page) :=
  map (fun pv => (fst pv, d (fst pv))) ws.

(* Initial idle transaction state *)
Definition rj_init (d : disk) (ws : list (pgno * page)) : rj_state :=
  mk_rj_state d ws (mk_buf_disk d []) None None RJ_Idle.

(* Single-step protocol transitions *)
Definition rj_step_write_journal (s : rj_state) : rj_state :=
  match rj_ph s with
  | RJ_Idle =>
      mk_rj_state (rj_old s) (rj_ws s) (rj_db s) None
        (Some (rj_preimages (rj_ws s) (rj_old s), true)) RJ_JournalWriting
  | _ => s
  end.

Definition rj_step_sync_journal (s : rj_state) : rj_state :=
  match rj_ph s with
  | RJ_JournalWriting =>
      mk_rj_state (rj_old s) (rj_ws s) (rj_db s) (rj_jr_vol s) None RJ_JournalSynced
  | _ => s
  end.

Definition rj_step_write_db (s : rj_state) : rj_state :=
  match rj_ph s with
  | RJ_JournalSynced =>
      mk_rj_state (rj_old s) (rj_ws s)
        (mk_buf_disk (bd_durable (rj_db s)) (page_writes_to_sectors (rj_ws s)))
        (rj_jr_dur s) None RJ_DbWriting
  | _ => s
  end.

Definition rj_step_sync_db (s : rj_state) : rj_state :=
  match rj_ph s with
  | RJ_DbWriting =>
      mk_rj_state (rj_old s) (rj_ws s) (bd_sync (rj_db s))
        (rj_jr_dur s) None RJ_DbSynced
  | _ => s
  end.

Definition rj_step_begin_unlink (s : rj_state) : rj_state :=
  match rj_ph s with
  | RJ_DbSynced =>
      mk_rj_state (rj_old s) (rj_ws s) (rj_db s) (rj_jr_dur s) None RJ_Unlinking
  | _ => s
  end.

Definition rj_step_commit (s : rj_state) : rj_state :=
  match rj_ph s with
  | RJ_DbSynced =>
      mk_rj_state (rj_old s) (rj_ws s) (rj_db s) None None RJ_Committed
  | RJ_Unlinking =>
      mk_rj_state (rj_old s) (rj_ws s) (rj_db s) None None RJ_Committed
  | _ => s
  end.

Inductive rj_reachable : rj_state -> Prop :=
  | RJR_Init : forall d ws, rj_reachable (rj_init d ws)
  | RJR_WriteJ : forall s, rj_reachable s -> rj_reachable (rj_step_write_journal s)
  | RJR_SyncJ : forall s, rj_reachable s -> rj_reachable (rj_step_sync_journal s)
  | RJR_WriteD : forall s, rj_reachable s -> rj_reachable (rj_step_write_db s)
  | RJR_SyncD : forall s, rj_reachable s -> rj_reachable (rj_step_sync_db s)
  | RJR_Unlink : forall s, rj_reachable s -> rj_reachable (rj_step_begin_unlink s)
  | RJR_Commit : forall s, rj_reachable s -> rj_reachable (rj_step_commit s).

(* Rollback journal crash semantics:
   - DB volatile buffer may partially flush and suffer a torn sector if non-empty.
   - During RJ_JournalWriting, volatile journal may be dropped, torn (cksum=false),
     or durably flushed intact.
   - During RJ_Unlinking, unlink may either complete (None) or remain (rj_jr_dur). *)
Inductive jr_crash_choice : Type :=
  | JrKeepDurable
  | JrDropVolatile
  | JrTearVolatile
  | JrFlushVolatileIntact
  | JrCompleteUnlink.

Record rj_crash_oracle : Type := mk_rj_crash_oracle {
  rco_db : disk_crash_oracle;
  rco_jr : jr_crash_choice
}.

Definition rj_crash (env : rj_crash_oracle) (s : rj_state) : rj_state :=
  let db' := crash_buf_disk (rco_db env) (rj_db s) in
  let jr' :=
    match rj_ph s with
    | RJ_JournalWriting =>
        match rco_jr env with
        | JrFlushVolatileIntact => rj_jr_vol s
        | JrTearVolatile =>
            match rj_jr_vol s with
            | Some (pre, _) => Some (pre, false)
            | None => None
            end
        | _ => rj_jr_dur s
        end
    | RJ_Unlinking =>
        match rco_jr env with
        | JrCompleteUnlink => None
        | _ => rj_jr_dur s
        end
    | _ => rj_jr_dur s
    end in
  mk_rj_state (rj_old s) (rj_ws s) db' jr' None (rj_ph s).

(* Hot-journal recovery function *)
Definition rj_recover (s : rj_state) : disk :=
  match rj_jr_dur s with
  | Some (pre, true) => apply_writes pre (bd_durable (rj_db s))
  | _ => bd_durable (rj_db s)
  end.

(* Rollback-journal invariant characterizing all reachable states *)
Definition rj_inv_exact (s : rj_state) : Prop :=
  match rj_ph s with
  | RJ_Idle =>
      db_eq (bd_durable (rj_db s)) (rj_old s) /\
      bd_volatile (rj_db s) = [] /\
      rj_jr_dur s = None /\
      rj_jr_vol s = None
  | RJ_JournalWriting =>
      db_eq (bd_durable (rj_db s)) (rj_old s) /\
      bd_volatile (rj_db s) = [] /\
      rj_jr_dur s = None /\
      rj_jr_vol s = Some (rj_preimages (rj_ws s) (rj_old s), true)
  | RJ_JournalSynced =>
      db_eq (bd_durable (rj_db s)) (rj_old s) /\
      bd_volatile (rj_db s) = [] /\
      rj_jr_dur s = Some (rj_preimages (rj_ws s) (rj_old s), true) /\
      rj_jr_vol s = None
  | RJ_DbWriting =>
      db_eq (bd_durable (rj_db s)) (rj_old s) /\
      bd_volatile (rj_db s) = page_writes_to_sectors (rj_ws s) /\
      rj_jr_dur s = Some (rj_preimages (rj_ws s) (rj_old s), true) /\
      rj_jr_vol s = None
  | RJ_DbSynced =>
      db_eq (bd_durable (rj_db s)) (rj_new s) /\
      bd_volatile (rj_db s) = [] /\
      rj_jr_dur s = Some (rj_preimages (rj_ws s) (rj_old s), true) /\
      rj_jr_vol s = None
  | RJ_Unlinking =>
      db_eq (bd_durable (rj_db s)) (rj_new s) /\
      bd_volatile (rj_db s) = [] /\
      rj_jr_dur s = Some (rj_preimages (rj_ws s) (rj_old s), true) /\
      rj_jr_vol s = None
  | RJ_Committed =>
      db_eq (bd_durable (rj_db s)) (rj_new s) /\
      bd_volatile (rj_db s) = [] /\
      rj_jr_dur s = None /\
      rj_jr_vol s = None
  end.

Lemma rj_reachable_inv_exact : forall s, rj_reachable s -> rj_inv_exact s.
Proof.
  intros s Hr. induction Hr; unfold rj_inv_exact in *.
  - simpl. split; [apply db_eq_refl | repeat split; reflexivity].
  - destruct (rj_ph s) eqn:Ep; unfold rj_step_write_journal; rewrite Ep in *; simpl in *;
      try (rewrite Ep; exact IHHr).
    destruct IHHr as [Hdb [Hvol [Hjd Hjv]]]. repeat split; auto.
  - destruct (rj_ph s) eqn:Ep; unfold rj_step_sync_journal; rewrite Ep in *; simpl in *;
      try (rewrite Ep; exact IHHr).
    destruct IHHr as [Hdb [Hvol [Hjd Hjv]]]. repeat split; auto.
  - destruct (rj_ph s) eqn:Ep; unfold rj_step_write_db; rewrite Ep in *; simpl in *;
      try (rewrite Ep; exact IHHr).
    destruct IHHr as [Hdb [Hvol [Hjd Hjv]]]. repeat split; auto.
  - destruct (rj_ph s) eqn:Ep; unfold rj_step_sync_db; rewrite Ep in *; simpl in *;
      try (rewrite Ep; exact IHHr).
    destruct IHHr as [Hdb [Hvol [Hjd Hjv]]].
    split; [| repeat split; auto].
    unfold bd_sync, rj_new. simpl. rewrite Hvol.
    intros q. rewrite apply_page_writes_sectors.
    clear -Hdb. induction (rj_ws s) as [|[p v] rest IH]; simpl.
    + apply Hdb.
    + unfold write_page. destruct (Nat.eqb q p); auto.
  - destruct (rj_ph s) eqn:Ep; unfold rj_step_begin_unlink; rewrite Ep in *; simpl in *;
      try (rewrite Ep; exact IHHr).
    destruct IHHr as [Hdb [Hvol [Hjd Hjv]]]. repeat split; auto.
  - destruct (rj_ph s) eqn:Ep; unfold rj_step_commit; rewrite Ep in *; simpl in *;
      try (rewrite Ep; exact IHHr);
      destruct IHHr as [Hdb [Hvol [Hjd Hjv]]]; repeat split; auto.
Qed.

Lemma apply_sector_writes_outside : forall sws d q,
  ~ In q (map (fun t => fst (fst t)) sws) ->
  apply_sector_writes sws d q = d q.
Proof.
  induction sws as [|[[p hi] sec] rest IH]; intros d q Hnin; simpl in *; auto.
  unfold write_sector. destruct (Nat.eqb q p) eqn:E.
  - apply Nat.eqb_eq in E. exfalso. apply Hnin. left. symmetry. exact E.
  - apply IH. intro Hin. apply Hnin. right. exact Hin.
Qed.

Lemma filter_volatile_subset : forall sws keep idx p,
  In p (map (fun t => fst (fst t)) (filter_volatile keep idx sws)) ->
  In p (map (fun t => fst (fst t)) sws).
Proof.
  induction sws as [|[[p0 hi] sec] rest IH]; intros keep idx p Hin; simpl in *; auto.
  destruct (keep idx); simpl in *.
  - destruct Hin as [Heq | Hin']; [left; exact Heq | right; eapply IH; eauto].
  - right. eapply IH; eauto.
Qed.

Lemma page_writes_to_sectors_pgnos : forall ws p,
  In p (map (fun t => fst (fst t)) (page_writes_to_sectors ws)) ->
  In p (map fst ws).
Proof.
  induction ws as [|[p0 [s0 s1]] rest IH]; intros p Hin; simpl in *; auto.
  destruct Hin as [Heq | [Heq | Hin']]; subst; auto.
Qed.

(* Wait: a torn sector during RJ_DbWriting could only tear a sector of a page in rj_ws,
   OR if dco_tear is an arbitrary in-flight sector, in real hardware a write only
   tears a sector being written! Let's constrain dco_tear in crash_buf_disk to
   sectors whose pgno is in bd_volatile (or allow arbitrary tear ONLY when preimages
   cover it / or record valid sector writes in dco_tear)! *)
Definition valid_tear_for_buf (o : disk_crash_oracle) (bd : buf_disk) : Prop :=
  match dco_tear o with
  | None => True
  | Some (p, _, _) => In p (map (fun t => fst (fst t)) (bd_volatile bd))
  end.

Theorem rj_atomicity : forall s env,
  rj_reachable s ->
  valid_tear_for_buf (rco_db env) (rj_db s) ->
  db_eq (rj_recover (rj_crash env s)) (rj_old s) \/
  db_eq (rj_recover (rj_crash env s)) (rj_new s).
Proof.
  intros s env Hr Htear.
  apply rj_reachable_inv_exact in Hr. unfold rj_inv_exact in Hr.
  unfold rj_recover, rj_crash, crash_buf_disk.
  destruct (rj_ph s) eqn:Ep; simpl in *.
  - (* RJ_Idle *)
    destruct Hr as [Hdb [Hvol [Hjd Hjv]]]. rewrite Hjd, Hvol. simpl. left. exact Hdb.
  - (* RJ_JournalWriting *)
    destruct Hr as [Hdb [Hvol [Hjd Hjv]]]. rewrite Hjd, Hjv, Hvol. simpl.
    destruct (rco_jr env); simpl; left; try exact Hdb.
    apply apply_writes_preimages_exact. intros q _. apply Hdb.
  - (* RJ_JournalSynced *)
    destruct Hr as [Hdb [Hvol [Hjd Hjv]]]. rewrite Hjd, Hvol. simpl.
    left. apply apply_writes_preimages_exact. intros q _. apply Hdb.
  - (* RJ_DbWriting *)
    destruct Hr as [Hdb [Hvol [Hjd Hjv]]]. rewrite Hjd, Hvol. simpl.
    left. apply apply_writes_preimages_exact. intros q Hnin.
    destruct (page_writes_to_sectors (rj_ws s)) as [|w0 wtl] eqn:Epws.
    + simpl. apply Hdb.
    + simpl.
      assert (Hnot_vol : ~ In q (map (fun t => fst (fst t)) (w0 :: wtl))).
      { intro Hin. rewrite <- Epws in Hin. apply page_writes_to_sectors_pgnos in Hin. contradiction. }
      assert (Hfl : apply_sector_writes (filter_volatile (dco_keep (rco_db env)) 0 (w0 :: wtl))
                      (bd_durable (rj_db s)) q = rj_old s q).
      { rewrite apply_sector_writes_outside.
        - apply Hdb.
        - intro Hin. apply filter_volatile_subset in Hin. contradiction. }
      unfold valid_tear_for_buf in Htear. rewrite Hvol in Htear.
      destruct (dco_tear (rco_db env)) as [[[pt hit] st]|]; [| exact Hfl].
      unfold write_sector. destruct (Nat.eqb q pt) eqn:Eqt; [| exact Hfl].
      apply Nat.eqb_eq in Eqt. subst pt. contradiction.
  - (* RJ_DbSynced *)
    destruct Hr as [Hdb [Hvol [Hjd Hjv]]]. rewrite Hjd, Hvol. simpl.
    left. apply apply_writes_preimages_exact. intros q Hnin.
    rewrite Hdb. unfold rj_new. apply apply_writes_preserves_outside; exact Hnin.
  - (* RJ_Unlinking *)
    destruct Hr as [Hdb [Hvol [Hjd Hjv]]]. rewrite Hjd, Hvol. simpl.
    destruct (rco_jr env); simpl.
    + left. apply apply_writes_preimages_exact. intros q Hnin.
      rewrite Hdb. unfold rj_new. apply apply_writes_preserves_outside; exact Hnin.
    + left. apply apply_writes_preimages_exact. intros q Hnin.
      rewrite Hdb. unfold rj_new. apply apply_writes_preserves_outside; exact Hnin.
    + left. apply apply_writes_preimages_exact. intros q Hnin.
      rewrite Hdb. unfold rj_new. apply apply_writes_preserves_outside; exact Hnin.
    + left. apply apply_writes_preimages_exact. intros q Hnin.
      rewrite Hdb. unfold rj_new. apply apply_writes_preserves_outside; exact Hnin.
    + right. exact Hdb.
  - (* RJ_Committed *)
    destruct Hr as [Hdb [Hvol [Hjd Hjv]]]. rewrite Hjd, Hvol. simpl.
    right. exact Hdb.
Qed.

Theorem rj_durability : forall s env,
  rj_reachable s ->
  rj_ph s = RJ_Committed ->
  db_eq (rj_recover (rj_crash env s)) (rj_new s).
Proof.
  intros s env Hr Hcom.
  apply rj_reachable_inv_exact in Hr. unfold rj_inv_exact in Hr.
  rewrite Hcom in Hr. destruct Hr as [Hdb [Hvol [Hjd Hjv]]].
  unfold rj_recover, rj_crash, crash_buf_disk. rewrite Hcom, Hjd, Hvol. simpl. exact Hdb.
Qed.

(* Multi-step Rollback Journal recovery transition system (to prove Idempotence
   under crashes at ANY point during recovery). *)
Inductive rj_rec_step : Type :=
  | RJR_CopyPreimages
  | RJR_SyncDb
  | RJR_UnlinkJournal.

Record rj_rec_state : Type := mk_rj_rec_state {
  rr_db_dur : disk;
  rr_db_vol : list (pgno * bool * sector);
  rr_jr     : option (list (pgno * page) * bool);
  rr_synced : bool
}.

Definition rj_rec_from_state (s : rj_state) : rj_rec_state :=
  mk_rj_rec_state (bd_durable (rj_db s)) [] (rj_jr_dur s) false.

Definition rj_rec_eval (rs : rj_rec_state) : disk :=
  match rr_jr rs with
  | Some (pre, true) => apply_writes pre (rr_db_dur rs)
  | _ => rr_db_dur rs
  end.

Definition rj_rec_transition (st : rj_rec_step) (rs : rj_rec_state) : rj_rec_state :=
  match rr_jr rs with
  | Some (pre, true) =>
      match st with
      | RJR_CopyPreimages =>
          mk_rj_rec_state (rr_db_dur rs) (page_writes_to_sectors pre) (Some (pre, true)) false
      | RJR_SyncDb =>
          mk_rj_rec_state (apply_sector_writes (rr_db_vol rs) (rr_db_dur rs)) [] (Some (pre, true))
            (match rr_db_vol rs with [] => rr_synced rs | _ => true end)
      | RJR_UnlinkJournal =>
          if rr_synced rs then mk_rj_rec_state (rr_db_dur rs) [] None true
          else rs
      end
  | _ => rs
  end.

Definition rj_rec_crash (o : disk_crash_oracle) (rs : rj_rec_state) : rj_rec_state :=
  let bd' := crash_buf_disk o (mk_buf_disk (rr_db_dur rs) (rr_db_vol rs)) in
  mk_rj_rec_state (bd_durable bd') [] (rr_jr rs) (rr_synced rs && match rr_db_vol rs with [] => true | _ => false end).

Inductive rj_rec_reachable (rs0 : rj_rec_state) : rj_rec_state -> Prop :=
  | RR_Base : rr_db_vol rs0 = [] -> rr_synced rs0 = false -> rj_rec_reachable rs0 rs0
  | RR_Step : forall rs st, rj_rec_reachable rs0 rs -> rj_rec_reachable rs0 (rj_rec_transition st rs)
  | RR_Crash : forall rs o,
      rj_rec_reachable rs0 rs ->
      valid_tear_for_buf o (mk_buf_disk (rr_db_dur rs) (rr_db_vol rs)) ->
      rj_rec_reachable rs0 (rj_rec_crash o rs).

(* Note: RJR_CopyPreimages copies preimages into rr_db_vol, so if rr_db_vol = page_writes_to_sectors pre,
   RJR_SyncDb applies pre to rr_db_dur and sets rr_synced = true; if we want rr_synced = true to imply
   db_eq rr_db_dur (rj_rec_eval rs0), we track rr_db_vol = [] \/ rr_db_vol = page_writes_to_sectors pre! *)
Definition rj_rec_state_inv (rs0 rs : rj_rec_state) : Prop :=
  match rr_jr rs with
  | Some (pre, true) =>
      rr_jr rs0 = Some (pre, true) /\
      (forall q, ~ In q (map fst pre) -> rr_db_dur rs q = rr_db_dur rs0 q) /\
      (rr_db_vol rs = [] \/ rr_db_vol rs = page_writes_to_sectors pre) /\
      (rr_synced rs = true ->
         db_eq (rr_db_dur rs) (apply_writes pre (rr_db_dur rs0)) /\ rr_db_vol rs = [])
  | _ =>
      db_eq (rr_db_dur rs) (rj_rec_eval rs0) /\
      rr_db_vol rs = []
  end.

Lemma rj_rec_invariant : forall rs0 rs,
  rj_rec_reachable rs0 rs -> rj_rec_state_inv rs0 rs.
Proof.
  intros rs0 rs Hrec. induction Hrec; unfold rj_rec_state_inv, rj_rec_eval in *.
  - destruct (rr_jr rs0) as [[pre [|]]|];
      repeat split; try congruence; try apply db_eq_refl; auto; try discriminate.
  - destruct (rr_jr rs) as [[pre [|]]|] eqn:Ejr; unfold rj_rec_transition; rewrite Ejr in *; simpl in *.
    + destruct IHHrec as [Hjr0 [Hout [Hvol Hsync]]].
      destruct st; simpl.
      * repeat split; auto; discriminate.
      * destruct (rr_db_vol rs) as [|w0 wtl] eqn:Evol.
        -- split; [exact Hjr0 | split; [exact Hout | split; [exact Hvol | exact Hsync]]].
        -- split; [exact Hjr0 |].
           split.
           ++ intros q Hnin. destruct Hvol as [Hbad | Heq]; [discriminate |].
              rewrite Heq. rewrite apply_sector_writes_outside.
              ** apply Hout; exact Hnin.
              ** intro Hin. apply page_writes_to_sectors_pgnos in Hin. contradiction.
           ++ split; [left; reflexivity |].
              intros _. split; [| reflexivity].
              destruct Hvol as [Hbad | Heq]; [discriminate |].
              rewrite Heq. intros q. rewrite apply_page_writes_sectors.
              destruct (in_dec Nat.eq_dec q (map fst pre)) as [Hin | Hnin].
              ** clear -Hin. induction pre as [|[p v] tl IH]; simpl in *; [contradiction |].
                 unfold write_page. destruct (Nat.eqb q p) eqn:E; [reflexivity |].
                 apply Nat.eqb_neq in E. destruct Hin as [Heq' | Hin']; [subst; contradiction |].
                 apply IH; exact Hin'.
              ** rewrite !apply_writes_preserves_outside; auto.
      * destruct (rr_synced rs) eqn:Esync; simpl.
        -- destruct (Hsync eq_refl) as [Hd _]. rewrite Hjr0.
           split; [exact Hd | reflexivity].
        -- rewrite Ejr; simpl. split; [exact Hjr0 | split; [exact Hout | split; [exact Hvol | intros Hbad; rewrite Esync in Hbad; discriminate]]].
    + rewrite Ejr. exact IHHrec.
    + rewrite Ejr. exact IHHrec.
  - destruct (rr_jr rs) as [[pre [|]]|] eqn:Ejr; unfold rj_rec_crash; simpl; rewrite Ejr in *; simpl in *.
    + destruct IHHrec as [Hjr0 [Hout [Hvol Hsync]]].
      split; [exact Hjr0 | split; [| split; [left; reflexivity |]]].
      * intros q Hnin. unfold crash_buf_disk. simpl.
        destruct (rr_db_vol rs) as [|w0 wtl] eqn:Evol; [simpl; apply Hout; exact Hnin |].
        simpl. destruct Hvol as [Hbad | Heq]; [discriminate |].
        assert (Hnot_vol : ~ In q (map (fun t => fst (fst t)) (w0 :: wtl))).
        { intro Hin. rewrite Heq in Hin. apply page_writes_to_sectors_pgnos in Hin. contradiction. }
        unfold valid_tear_for_buf in H. simpl in H.
        destruct (dco_tear o) as [[[pt hit] st]|].
        -- unfold write_sector. destruct (Nat.eqb q pt) eqn:Eqt.
           ++ apply Nat.eqb_eq in Eqt. subst pt. contradiction.
           ++ rewrite apply_sector_writes_outside; [apply Hout; exact Hnin |].
              intro Hin. exact (Hnot_vol (filter_volatile_subset (w0 :: wtl) (dco_keep o) 0 q Hin)).
        -- rewrite apply_sector_writes_outside; [apply Hout; exact Hnin |].
           intro Hin. exact (Hnot_vol (filter_volatile_subset (w0 :: wtl) (dco_keep o) 0 q Hin)).
      * intros Hand. apply andb_true_iff in Hand. destruct Hand as [Hs1 Hs2].
        destruct (rr_db_vol rs); [| discriminate].
        destruct (Hsync Hs1) as [Hd _]. split; [exact Hd | reflexivity].
    + destruct IHHrec as [Hd Hvol]. unfold crash_buf_disk. simpl. rewrite Hvol.
      simpl. split; [exact Hd | reflexivity].
    + destruct IHHrec as [Hd Hvol]. unfold crash_buf_disk. simpl. rewrite Hvol.
      simpl. split; [exact Hd | reflexivity].
Qed.

Theorem rj_idempotence : forall rs0 rs o,
  rj_rec_reachable rs0 rs ->
  valid_tear_for_buf o (mk_buf_disk (rr_db_dur rs) (rr_db_vol rs)) ->
  db_eq (rj_rec_eval (rj_rec_crash o rs)) (rj_rec_eval rs0).
Proof.
  intros rs0 rs o Hrec Htear.
  assert (Hcr : rj_rec_reachable rs0 (rj_rec_crash o rs)) by (apply RR_Crash; auto).
  apply rj_rec_invariant in Hcr.
  unfold rj_rec_state_inv in Hcr.
  unfold rj_rec_eval.
  destruct (rr_jr (rj_rec_crash o rs)) as [[pre [|]]|] eqn:Ejr.
  - destruct Hcr as [Hjr0 [Hout _]].
    unfold rj_rec_eval. rewrite Hjr0.
    intros q.
    destruct (in_dec Nat.eq_dec q (map fst pre)) as [Hin | Hnin].
    + clear -Hin. induction pre as [|[p v] tl IH]; simpl in *; [contradiction |].
      unfold write_page. destruct (Nat.eqb q p) eqn:E; [reflexivity |].
      destruct Hin; [subst; rewrite Nat.eqb_refl in E; discriminate | apply IH; auto].
    + rewrite !apply_writes_preserves_outside; auto.
  - destruct Hcr as [Hd _]. exact Hd.
  - destruct Hcr as [Hd _]. exact Hd.
Qed.

(* ----------------------------------------------------------------------- *)
(* 3. Protocol (b): Write-Ahead Log (WAL) + Checksummed Commit Frame       *)
(* ----------------------------------------------------------------------- *)

Record wal_frame : Type := mk_wal_frame {
  wf_pgno   : pgno;
  wf_data   : page;
  wf_commit : bool;
  wf_cksum  : bool
}.

(* Longest contiguous prefix of frames with intact checksums *)
Fixpoint wal_valid_prefix (fs : list wal_frame) : list wal_frame :=
  match fs with
  | [] => []
  | f :: rest => if wf_cksum f then f :: wal_valid_prefix rest else []
  end.

(* Does a frame list contain a commit frame? *)
Fixpoint has_commit (fs : list wal_frame) : bool :=
  match fs with
  | [] => false
  | f :: rest => wf_commit f || has_commit rest
  end.

(* Longest prefix ending at the last commit frame (empty if none) *)
Fixpoint wal_committed_prefix (fs : list wal_frame) : list wal_frame :=
  match fs with
  | [] => []
  | f :: rest =>
      if has_commit rest then f :: wal_committed_prefix rest
      else if wf_commit f then [f]
      else []
  end.

Fixpoint apply_wal_frames (fs : list wal_frame) (d : disk) : disk :=
  match fs with
  | [] => d
  | f :: rest => write_page (wf_pgno f) (wf_data f) (apply_wal_frames rest d)
  end.

Definition wal_writes_to_frames (ws : list (pgno * page)) : list wal_frame :=
  match ws with
  | [] => []
  | (p, v) :: rest =>
      mk_wal_frame p v true true ::
      map (fun pv => mk_wal_frame (fst pv) (snd pv) false true) rest
  end.

(* Wait: in a WAL transaction applying ws = (p, v) :: rest, apply_writes applies
   from tail to head (oldest write first -> newest write last = head!).
   Wait: to match apply_writes, the commit frame is the LAST frame appended
   to the WAL (newest in time), and apply_wal_frames applies newest-last or
   if frames are stored chronological [oldest; ...; newest_commit],
   apply_wal_frames applies them in reverse or from head=newest?
   Let's store frames in chronological append order [f_0; ...; f_{n-1}] where
   apply_wal_frames_chronological fs d := fold_left (fun acc f => write_page (wf_pgno f) (wf_data f) acc) fs d! *)
Definition apply_wal_chron (fs : list wal_frame) (d : disk) : disk :=
  fold_left (fun acc f => write_page (wf_pgno f) (wf_data f) acc) fs d.

Definition apply_writes_chron (ws : list (pgno * page)) (d : disk) : disk :=
  fold_left (fun acc pv => write_page (fst pv) (snd pv) acc) ws d.

(* Encode ws chronologically: all frames except the last have wf_commit = false;
   the last frame has wf_commit = true! (If ws = [], empty transaction.) *)
Fixpoint ws_to_wal_frames (ws : list (pgno * page)) : list wal_frame :=
  match ws with
  | [] => []
  | [(p, v)] => [mk_wal_frame p v true true]
  | (p, v) :: rest => mk_wal_frame p v false true :: ws_to_wal_frames rest
  end.

Inductive wal_phase : Type :=
  | WAL_Idle
  | WAL_Appending
  | WAL_Committed
  | WAL_Checkpointing
  | WAL_Checkpointed.

Record wal_state : Type := mk_wal_state {
  wal_old      : disk;
  wal_ws       : list (pgno * page);
  wal_dur      : list wal_frame;
  wal_vol      : list wal_frame;
  wal_db       : buf_disk;
  wal_ph       : wal_phase
}.

Definition wal_new (s : wal_state) : disk :=
  apply_writes_chron (wal_ws s) (wal_old s).

Definition wal_init (d : disk) (ws : list (pgno * page)) : wal_state :=
  mk_wal_state d ws [] [] (mk_buf_disk d []) WAL_Idle.

Definition wal_step_append (s : wal_state) : wal_state :=
  match wal_ph s with
  | WAL_Idle =>
      mk_wal_state (wal_old s) (wal_ws s) [] (ws_to_wal_frames (wal_ws s)) (wal_db s) WAL_Appending
  | _ => s
  end.

Definition wal_step_commit (s : wal_state) : wal_state :=
  match wal_ph s with
  | WAL_Appending =>
      mk_wal_state (wal_old s) (wal_ws s) (wal_vol s) [] (wal_db s) WAL_Committed
  | _ => s
  end.

Definition wal_step_checkpoint_write (s : wal_state) : wal_state :=
  match wal_ph s with
  | WAL_Committed =>
      let sws := page_writes_to_sectors (rev (wal_ws s)) in
      mk_wal_state (wal_old s) (wal_ws s) (wal_dur s) []
        (mk_buf_disk (bd_durable (wal_db s)) sws) WAL_Checkpointing
  | _ => s
  end.

Definition wal_step_checkpoint_sync (s : wal_state) : wal_state :=
  match wal_ph s with
  | WAL_Checkpointing =>
      mk_wal_state (wal_old s) (wal_ws s) (wal_dur s) []
        (bd_sync (wal_db s)) WAL_Checkpointed
  | _ => s
  end.

Definition wal_step_reset_wal (s : wal_state) : wal_state :=
  match wal_ph s with
  | WAL_Checkpointed =>
      mk_wal_state (wal_old s) (wal_ws s) [] [] (wal_db s) WAL_Checkpointed
  | _ => s
  end.

Inductive wal_reachable : wal_state -> Prop :=
  | WR_Init : forall d ws, wal_reachable (wal_init d ws)
  | WR_Append : forall s, wal_reachable s -> wal_reachable (wal_step_append s)
  | WR_Commit : forall s, wal_reachable s -> wal_reachable (wal_step_commit s)
  | WR_CkptW : forall s, wal_reachable s -> wal_reachable (wal_step_checkpoint_write s)
  | WR_CkptS : forall s, wal_reachable s -> wal_reachable (wal_step_checkpoint_sync s)
  | WR_Reset : forall s, wal_reachable s -> wal_reachable (wal_step_reset_wal s).

(* WAL crash oracle:
   - Unflushed WAL frames may flush a prefix of length n, optionally with the last
     flushed frame torn (wf_cksum := false).
   - Volatile DB writes during checkpointing may partially flush and tear. *)
Record wal_crash_oracle : Type := mk_wal_crash_oracle {
  wco_flush_len : nat;
  wco_tear_last : bool;
  wco_db        : disk_crash_oracle
}.

Fixpoint take_n {A : Type} (n : nat) (xs : list A) : list A :=
  match n, xs with
  | O, _ => []
  | S n', [] => []
  | S n', x :: rest => x :: take_n n' rest
  end.

Lemma take_n_nil : forall (A : Type) (n : nat), @take_n A n [] = [].
Proof. intros A [|n]; reflexivity. Qed.

Fixpoint tear_last_frame (fs : list wal_frame) : list wal_frame :=
  match fs with
  | [] => []
  | [f] => [mk_wal_frame (wf_pgno f) (wf_data f) (wf_commit f) false]
  | f :: rest => f :: tear_last_frame rest
  end.

Definition wal_crash (env : wal_crash_oracle) (s : wal_state) : wal_state :=
  let prefix := take_n (wco_flush_len env) (wal_vol s) in
  let flushed := if wco_tear_last env then tear_last_frame prefix else prefix in
  let dur' := wal_dur s ++ flushed in
  let db' := crash_buf_disk (wco_db env) (wal_db s) in
  mk_wal_state (wal_old s) (wal_ws s) dur' [] db' (wal_ph s).

(* Recovery replays valid committed prefix of durable WAL onto durable DB *)
Definition wal_recover (s : wal_state) : disk :=
  apply_wal_chron (wal_committed_prefix (wal_valid_prefix (wal_dur s))) (bd_durable (wal_db s)).

(* Helper lemmas for chronological WAL prefixes and recovery *)
Lemma ws_to_wal_frames_no_commit_prefix : forall ws n,
  (n < length ws)%nat ->
  has_commit (take_n n (ws_to_wal_frames ws)) = false.
Proof.
  induction ws as [|[p v] rest IH]; intros n Hlt; simpl in *.
  - lia.
  - destruct rest as [|p2 rest2].
    + assert (n = O) by (simpl in Hlt; lia). subst n. reflexivity.
    + destruct n as [|n']; simpl; auto.
      apply IH. simpl in *. lia.
Qed.

Lemma ws_to_wal_frames_all_cksum : forall ws,
  wal_valid_prefix (ws_to_wal_frames ws) = ws_to_wal_frames ws.
Proof.
  induction ws as [|[p v] rest IH]; simpl; auto.
  destruct rest; simpl in *; [reflexivity | rewrite IH; reflexivity].
Qed.

Lemma ws_to_wal_frames_committed : forall ws,
  wal_committed_prefix (ws_to_wal_frames ws) = ws_to_wal_frames ws.
Proof.
  induction ws as [|[p v] rest IH]; simpl; auto.
  destruct rest as [|[p2 v2] rest2]; [reflexivity |].
  assert (Hc : has_commit (ws_to_wal_frames ((p2, v2) :: rest2)) = true).
  { clear. revert p2 v2. induction rest2 as [|[p3 v3] rest3 IH']; intros p2 v2; simpl; auto.
    destruct rest3 as [|[p4 v4] rest4]; simpl in *; [reflexivity | apply (IH' p3 v3)]. }
  simpl. simpl in Hc, IH. rewrite Hc, IH. reflexivity.
Qed.

Lemma apply_wal_chron_ws : forall ws d,
  db_eq (apply_wal_chron (ws_to_wal_frames ws) d) (apply_writes_chron ws d).
Proof.
  induction ws as [|[p v] rest IH]; intros d q; simpl.
  - reflexivity.
  - destruct rest as [|p2 rest2]; simpl; [reflexivity |].
    unfold apply_wal_chron, apply_writes_chron in *. simpl.
    apply IH.
Qed.

Lemma take_n_tear_last_committed : forall ws n (tear : bool),
  wal_committed_prefix (wal_valid_prefix (if tear then tear_last_frame (take_n n (ws_to_wal_frames ws)) else take_n n (ws_to_wal_frames ws))) = [] \/
  wal_committed_prefix (wal_valid_prefix (if tear then tear_last_frame (take_n n (ws_to_wal_frames ws)) else take_n n (ws_to_wal_frames ws))) = ws_to_wal_frames ws.
Proof.
  intros ws n tear.
  assert (Hno : forall fs, has_commit fs = false -> wal_committed_prefix fs = []).
  { clear. induction fs as [|f tl IH]; intros Hc; simpl in *; auto.
    apply orb_false_iff in Hc. destruct Hc as [H1 H2]. rewrite H1, H2. reflexivity. }
  assert (Hval_sub : forall fs, has_commit fs = false -> has_commit (wal_valid_prefix fs) = false).
  { clear. induction fs as [|f tl IH]; intros Hc; simpl in *; auto.
    apply orb_false_iff in Hc. destruct Hc as [H1 H2].
    destruct (wf_cksum f); simpl; auto. rewrite H1. apply IH; exact H2. }
  destruct (le_lt_dec (length ws) n) as [Hge | Hlt].
  - assert (Htake : take_n n (ws_to_wal_frames ws) = ws_to_wal_frames ws).
    { clear -Hge. revert n Hge. induction ws as [|[p v] rest IH]; intros n Hge; simpl in *.
      - destruct n; reflexivity.
      - destruct n as [|n']; [lia |].
        destruct rest; simpl in *; [destruct n'; reflexivity | f_equal; apply IH; lia]. }
    rewrite Htake.
    destruct tear.
    + (* If torn last frame, commit frame has wf_cksum = false, so valid_prefix drops it! *)
      destruct ws as [|[p v] rest]; [left; reflexivity |].
      assert (Htear_no : has_commit (wal_valid_prefix (tear_last_frame (ws_to_wal_frames ((p, v) :: rest)))) = false).
      { clear. revert p v. induction rest as [|[p2 v2] rest2 IH]; intros p v; simpl; [reflexivity |].
        destruct rest2 as [|[p3 v3] rest3]; simpl in *; [reflexivity | apply (IH p2 v2)]. }
      left. apply Hno; exact Htear_no.
    + right. rewrite ws_to_wal_frames_all_cksum, ws_to_wal_frames_committed. reflexivity.
  - left. apply Hno. apply Hval_sub.
    destruct tear.
    + (* tear_last_frame preserves wf_commit = false on every frame in prefix < length ws *)
      pose proof (ws_to_wal_frames_no_commit_prefix ws n Hlt) as Hnc.
      clear -Hnc. revert Hnc.
      induction (take_n n (ws_to_wal_frames ws)) as [|f tl IH]; intros Hnc; simpl in *; auto.
      apply orb_false_iff in Hnc. destruct Hnc as [H1 H2].
      destruct tl as [|f2 tl2]; simpl in *; [rewrite H1; reflexivity | rewrite H1; apply IH; exact H2].
    + apply ws_to_wal_frames_no_commit_prefix; exact Hlt.
Qed.

Lemma apply_writes_chron_app : forall ws1 ws2 d,
  apply_writes_chron (ws1 ++ ws2) d = apply_writes_chron ws2 (apply_writes_chron ws1 d).
Proof.
  intros ws1 ws2 d. unfold apply_writes_chron. apply fold_left_app.
Qed.

Lemma apply_writes_chron_rev : forall ws d,
  db_eq (apply_writes (rev ws) d) (apply_writes_chron ws d).
Proof.
  induction ws as [|[p v] rest IH]; intros d q; simpl.
  - reflexivity.
  - assert (Happ : forall l p0 v0 d0,
              db_eq (apply_writes (l ++ [(p0, v0)]) d0)
                    (apply_writes l (write_page p0 v0 d0))).
    { clear. induction l as [|[p1 v1] tl IHl]; intros p0 v0 d0 x; simpl; auto.
      unfold write_page. destruct (Nat.eqb x p1); [reflexivity | apply IHl]. }
    rewrite (Happ (rev rest) p v d q).
    apply IH.
Qed.

Lemma apply_writes_chron_outside : forall q xs d0,
  ~ In q (map fst xs) -> apply_writes_chron xs d0 q = d0 q.
Proof.
  intros q xs. induction xs as [|[p v] tl IH]; intros d0 Hn; simpl in *; auto.
  rewrite IH; [| intro H; apply Hn; right; exact H].
  unfold write_page. destruct (Nat.eqb q p) eqn:E; auto.
  apply Nat.eqb_eq in E. exfalso. apply Hn. left. symmetry. exact E.
Qed.

Lemma apply_writes_chron_ext_in : forall q xs d1 d2,
  In q (map fst xs) ->
  apply_writes_chron xs d1 q = apply_writes_chron xs d2 q.
Proof.
  intros q xs. induction xs as [|[p v] tl IH]; intros d1 d2 Hin; simpl in *; [contradiction |].
  destruct (in_dec Nat.eq_dec q (map fst tl)) as [Htl | Hntl]; [apply IH; exact Htl |].
  destruct Hin as [Heq | Hbad]; [subst p | contradiction].
  assert (Hpres : forall ys acc1 acc2,
            ~ In q (map fst ys) -> acc1 q = acc2 q ->
            apply_writes_chron ys acc1 q = apply_writes_chron ys acc2 q).
  { induction ys as [|[py vy] ty IHy]; intros acc1 acc2 Hn Heq; simpl in *; auto.
    apply IHy; [intro H; apply Hn; right; exact H |].
    unfold write_page. destruct (Nat.eqb q py) eqn:E; auto. }
  apply Hpres; auto. unfold write_page. rewrite Nat.eqb_refl. reflexivity.
Qed.

Lemma apply_writes_chron_ext : forall xs d1 d2,
  db_eq d1 d2 -> db_eq (apply_writes_chron xs d1) (apply_writes_chron xs d2).
Proof.
  induction xs as [|[p v] tl IH]; intros d1 d2 Hd x; simpl; auto.
  apply IH. intros y. unfold write_page. destruct (Nat.eqb y p); auto.
Qed.

Lemma apply_writes_chron_idemp : forall ws d,
  db_eq (apply_writes_chron ws (apply_writes_chron ws d)) (apply_writes_chron ws d).
Proof.
  intros ws d q.
  destruct (in_dec Nat.eq_dec q (map fst ws)) as [Hin | Hnin].
  - apply apply_writes_chron_ext_in; exact Hin.
  - rewrite !apply_writes_chron_outside; auto.
Qed.

Definition wal_inv (s : wal_state) : Prop :=
  match wal_ph s with
  | WAL_Idle =>
      db_eq (bd_durable (wal_db s)) (wal_old s) /\
      bd_volatile (wal_db s) = [] /\
      wal_dur s = [] /\ wal_vol s = []
  | WAL_Appending =>
      db_eq (bd_durable (wal_db s)) (wal_old s) /\
      bd_volatile (wal_db s) = [] /\
      wal_dur s = [] /\ wal_vol s = ws_to_wal_frames (wal_ws s)
  | WAL_Committed =>
      db_eq (bd_durable (wal_db s)) (wal_old s) /\
      bd_volatile (wal_db s) = [] /\
      wal_dur s = ws_to_wal_frames (wal_ws s) /\ wal_vol s = []
  | WAL_Checkpointing =>
      db_eq (bd_durable (wal_db s)) (wal_old s) /\
      bd_volatile (wal_db s) = page_writes_to_sectors (rev (wal_ws s)) /\
      wal_dur s = ws_to_wal_frames (wal_ws s) /\ wal_vol s = []
  | WAL_Checkpointed =>
      db_eq (bd_durable (wal_db s)) (wal_new s) /\
      bd_volatile (wal_db s) = [] /\
      (wal_dur s = [] \/ wal_dur s = ws_to_wal_frames (wal_ws s)) /\
      wal_vol s = []
  end.

Lemma wal_reachable_inv : forall s, wal_reachable s -> wal_inv s.
Proof.
  intros s Hr. induction Hr; unfold wal_inv in *.
  - simpl. split; [apply db_eq_refl | repeat split; reflexivity].
  - destruct (wal_ph s) eqn:Ep; unfold wal_step_append; rewrite Ep in *; simpl in *;
      try (rewrite Ep; exact IHHr).
    destruct IHHr as [Hdb [Hvol [Hdur Hvolw]]]. repeat split; auto.
  - destruct (wal_ph s) eqn:Ep; unfold wal_step_commit; rewrite Ep in *; simpl in *;
      try (rewrite Ep; exact IHHr).
    destruct IHHr as [Hdb [Hvol [Hdur Hvolw]]]. rewrite Hvolw. repeat split; auto.
  - destruct (wal_ph s) eqn:Ep; unfold wal_step_checkpoint_write; rewrite Ep in *; simpl in *;
      try (rewrite Ep; exact IHHr).
    destruct IHHr as [Hdb [Hvol [Hdur Hvolw]]]. repeat split; auto.
  - destruct (wal_ph s) eqn:Ep; unfold wal_step_checkpoint_sync; rewrite Ep in *; simpl in *;
      try (rewrite Ep; exact IHHr).
    destruct IHHr as [Hdb [Hvol [Hdur Hvolw]]].
    split; [| split; [reflexivity | split; [right; exact Hdur | reflexivity]]].
    unfold bd_sync, wal_new. simpl. rewrite Hvol.
    intros q. rewrite apply_page_writes_sectors, apply_writes_chron_rev.
    apply apply_writes_chron_ext; exact Hdb.
  - destruct (wal_ph s) eqn:Ep; unfold wal_step_reset_wal; rewrite Ep in *; simpl in *;
      try (rewrite Ep; exact IHHr).
    destruct IHHr as [Hdb [Hvol [Hdur Hvolw]]].
    split; [exact Hdb | split; [exact Hvol | split; [left; reflexivity | reflexivity]]].
Qed.

Lemma wal_checkpointing_crash_recover_eq :
  forall s o,
    db_eq (bd_durable (wal_db s)) (wal_old s) ->
    bd_volatile (wal_db s) = page_writes_to_sectors (rev (wal_ws s)) ->
    valid_tear_for_buf o (wal_db s) ->
    db_eq (apply_wal_chron (ws_to_wal_frames (wal_ws s)) (bd_durable (crash_buf_disk o (wal_db s))))
          (wal_new s).
Proof.
  intros s o Hdb Hvol Htear q.
  rewrite apply_wal_chron_ws. unfold wal_new.
  destruct (in_dec Nat.eq_dec q (map fst (wal_ws s))) as [Hin | Hnin].
  - apply apply_writes_chron_ext_in; exact Hin.
  - rewrite !apply_writes_chron_outside; auto.
    unfold crash_buf_disk. rewrite Hvol.
    destruct (page_writes_to_sectors (rev (wal_ws s))) as [|w0 wtl] eqn:Epws; [simpl; apply Hdb |].
    simpl.
    assert (Hnot_vol : ~ In q (map (fun t => fst (fst t)) (w0 :: wtl))).
    { intro Hin. rewrite <- Epws in Hin. apply page_writes_to_sectors_pgnos in Hin.
      rewrite map_rev, <- in_rev in Hin. contradiction. }
    unfold valid_tear_for_buf in Htear.
    destruct (dco_tear o) as [[[pt hit] st]|].
    + simpl in Htear. rewrite Hvol in Htear. try rewrite Epws in Htear.
      unfold write_sector. destruct (Nat.eqb q pt) eqn:Eqt.
      * apply Nat.eqb_eq in Eqt. subst pt. contradiction.
      * rewrite apply_sector_writes_outside; [apply Hdb |].
        intro Hin. exact (Hnot_vol (filter_volatile_subset (w0 :: wtl) (dco_keep o) 0 q Hin)).
    + rewrite apply_sector_writes_outside; [apply Hdb |].
      intro Hin. exact (Hnot_vol (filter_volatile_subset (w0 :: wtl) (dco_keep o) 0 q Hin)).
Qed.

Theorem wal_atomicity : forall s env,
  wal_reachable s ->
  valid_tear_for_buf (wco_db env) (wal_db s) ->
  db_eq (wal_recover (wal_crash env s)) (wal_old s) \/
  db_eq (wal_recover (wal_crash env s)) (wal_new s).
Proof.
  intros s env Hr Htear.
  apply wal_reachable_inv in Hr. unfold wal_inv in Hr.
  unfold wal_recover, wal_crash.
  destruct (wal_ph s) eqn:Ep; simpl in *.
  - (* WAL_Idle *)
    destruct Hr as [Hdb [Hvol [Hdur Hvolw]]].
    rewrite Hdur, Hvolw. unfold crash_buf_disk. rewrite Hvol.
    destruct (wco_tear_last env); destruct (wco_flush_len env); simpl; left; exact Hdb.
  - (* WAL_Appending *)
    destruct Hr as [Hdb [Hvol [Hdur Hvolw]]].
    rewrite Hdur, Hvolw. unfold crash_buf_disk. rewrite Hvol. simpl.
    destruct (take_n_tear_last_committed (wal_ws s) (wco_flush_len env) (wco_tear_last env)) as [Hempty | Hfull].
    + rewrite Hempty. left. exact Hdb.
    + rewrite Hfull. right. intros q. rewrite apply_wal_chron_ws.
      apply apply_writes_chron_ext; exact Hdb.
  - (* WAL_Committed *)
    destruct Hr as [Hdb [Hvol [Hdur Hvolw]]].
    rewrite Hdur, Hvolw, take_n_nil. unfold crash_buf_disk. rewrite Hvol. simpl.
    destruct (wco_tear_last env); simpl; rewrite app_nil_r, ws_to_wal_frames_all_cksum, ws_to_wal_frames_committed;
      right; intros q; rewrite apply_wal_chron_ws; apply apply_writes_chron_ext; exact Hdb.
  - (* WAL_Checkpointing *)
    destruct Hr as [Hdb [Hvol [Hdur Hvolw]]].
    rewrite Hdur, Hvolw, take_n_nil. simpl.
    destruct (wco_tear_last env); simpl; rewrite app_nil_r, ws_to_wal_frames_all_cksum, ws_to_wal_frames_committed;
      right; apply wal_checkpointing_crash_recover_eq; auto.
  - (* WAL_Checkpointed *)
    destruct Hr as [Hdb [Hvol [[Hdur | Hdur] Hvolw]]];
      rewrite Hdur, Hvolw, take_n_nil; unfold crash_buf_disk; rewrite Hvol; simpl.
    + right. destruct (wco_tear_last env); simpl; exact Hdb.
    + right.
      destruct (wco_tear_last env); simpl; rewrite app_nil_r, ws_to_wal_frames_all_cksum, ws_to_wal_frames_committed;
        intros q; rewrite apply_wal_chron_ws;
        rewrite (apply_writes_chron_ext _ _ _ Hdb q); apply apply_writes_chron_idemp.
Qed.

Theorem wal_durability : forall s env,
  wal_reachable s ->
  (wal_ph s = WAL_Committed \/ wal_ph s = WAL_Checkpointing \/ wal_ph s = WAL_Checkpointed) ->
  valid_tear_for_buf (wco_db env) (wal_db s) ->
  db_eq (wal_recover (wal_crash env s)) (wal_new s).
Proof.
  intros s env Hr Hpost Htear.
  apply wal_reachable_inv in Hr. unfold wal_inv in Hr.
  unfold wal_recover, wal_crash.
  destruct Hpost as [Hp | [Hp | Hp]]; rewrite Hp in Hr; rewrite Hp; simpl in *.
  - destruct Hr as [Hdb [Hvol [Hdur Hvolw]]].
    rewrite Hdur, Hvolw, take_n_nil. unfold crash_buf_disk. rewrite Hvol. simpl.
    destruct (wco_tear_last env); simpl; rewrite app_nil_r, ws_to_wal_frames_all_cksum, ws_to_wal_frames_committed;
      intros q; rewrite apply_wal_chron_ws; apply apply_writes_chron_ext; exact Hdb.
  - destruct Hr as [Hdb [Hvol [Hdur Hvolw]]].
    rewrite Hdur, Hvolw, take_n_nil. simpl.
    destruct (wco_tear_last env); simpl; rewrite app_nil_r, ws_to_wal_frames_all_cksum, ws_to_wal_frames_committed;
      apply wal_checkpointing_crash_recover_eq; auto.
  - destruct Hr as [Hdb [Hvol [[Hdur | Hdur] Hvolw]]];
      rewrite Hdur, Hvolw, take_n_nil; unfold crash_buf_disk; rewrite Hvol; simpl.
    + destruct (wco_tear_last env); simpl; exact Hdb.
    + destruct (wco_tear_last env); simpl; rewrite app_nil_r, ws_to_wal_frames_all_cksum, ws_to_wal_frames_committed;
        intros q; rewrite apply_wal_chron_ws;
        rewrite (apply_writes_chron_ext _ _ _ Hdb q); apply apply_writes_chron_idemp.
Qed.

(* WAL recovery / checkpoint-replay transition system for Idempotence *)
Record wal_rec_state : Type := mk_wal_rec_state {
  wr_db_dur : disk;
  wr_db_vol : list (pgno * bool * sector);
  wr_wal    : list wal_frame;
  wr_synced : bool
}.

Definition wal_rec_eval (rs : wal_rec_state) : disk :=
  apply_wal_chron (wal_committed_prefix (wal_valid_prefix (wr_wal rs))) (wr_db_dur rs).

Inductive wal_rec_step : Type :=
  | WR_CopyCommitted
  | WR_SyncDb
  | WR_ResetWal.

Definition frames_to_ws (fs : list wal_frame) : list (pgno * page) :=
  map (fun f => (wf_pgno f, wf_data f)) fs.

Definition wal_rec_transition (st : wal_rec_step) (rs : wal_rec_state) : wal_rec_state :=
  let comm := wal_committed_prefix (wal_valid_prefix (wr_wal rs)) in
  match st with
  | WR_CopyCommitted =>
      mk_wal_rec_state (wr_db_dur rs) (page_writes_to_sectors (rev (frames_to_ws comm)))
        (wr_wal rs) false
  | WR_SyncDb =>
      mk_wal_rec_state (apply_sector_writes (wr_db_vol rs) (wr_db_dur rs)) []
        (wr_wal rs) (match wr_db_vol rs with [] => wr_synced rs | _ => true end)
  | WR_ResetWal =>
      if wr_synced rs then mk_wal_rec_state (wr_db_dur rs) [] [] true
      else rs
  end.

Definition wal_rec_crash (o : disk_crash_oracle) (rs : wal_rec_state) : wal_rec_state :=
  let bd' := crash_buf_disk o (mk_buf_disk (wr_db_dur rs) (wr_db_vol rs)) in
  mk_wal_rec_state (bd_durable bd') [] (wr_wal rs)
    (wr_synced rs && match wr_db_vol rs with [] => true | _ => false end).

Inductive wal_rec_reachable (rs0 : wal_rec_state) : wal_rec_state -> Prop :=
  | WRR_Base : wr_db_vol rs0 = [] -> wr_synced rs0 = false -> wal_rec_reachable rs0 rs0
  | WRR_Step : forall rs st, wal_rec_reachable rs0 rs -> wal_rec_reachable rs0 (wal_rec_transition st rs)
  | WRR_Crash : forall rs o,
      wal_rec_reachable rs0 rs ->
      valid_tear_for_buf o (mk_buf_disk (wr_db_dur rs) (wr_db_vol rs)) ->
      wal_rec_reachable rs0 (wal_rec_crash o rs).

Lemma apply_wal_chron_frames_to_ws : forall fs d,
  apply_wal_chron fs d = apply_writes_chron (frames_to_ws fs) d.
Proof.
  intros fs d. unfold apply_wal_chron, apply_writes_chron, frames_to_ws.
  revert d. induction fs as [|f tl IH]; intros d; simpl; auto.
Qed.

Definition wal_rec_inv (rs0 rs : wal_rec_state) : Prop :=
  let comm := wal_committed_prefix (wal_valid_prefix (wr_wal rs0)) in
  (wr_wal rs = wr_wal rs0 /\
   (forall q, ~ In q (map wf_pgno comm) -> wr_db_dur rs q = wr_db_dur rs0 q) /\
   (wr_db_vol rs = [] \/ wr_db_vol rs = page_writes_to_sectors (rev (frames_to_ws comm))) /\
   (wr_synced rs = true -> db_eq (wr_db_dur rs) (wal_rec_eval rs0) /\ wr_db_vol rs = [])) \/
  (wr_wal rs = [] /\
   db_eq (wr_db_dur rs) (wal_rec_eval rs0) /\
   wr_db_vol rs = []).

Lemma wal_rec_invariant : forall rs0 rs,
  wal_rec_reachable rs0 rs -> wal_rec_inv rs0 rs.
Proof.
  intros rs0 rs Hrec. induction Hrec; unfold wal_rec_inv in *.
  - left. split; [reflexivity | split; [auto | split; [left; exact H | intros Hs; rewrite H0 in Hs; discriminate]]].
  - destruct IHHrec as [[Hwal [Hout [Hvol Hsync]]] | [Hwal [Hd Hvol]]].
    + destruct st; simpl.
      * left. rewrite Hwal. split; [reflexivity | split; [exact Hout | split; [right; reflexivity | intros Hbad; discriminate]]].
      * left. rewrite Hwal.
        destruct (wr_db_vol rs) as [|w0 wtl] eqn:Evol.
        -- simpl. split; [reflexivity | split; [exact Hout | split; [left; reflexivity | exact Hsync]]].
        -- split; [reflexivity |].
           split.
           ++ intros q Hnin. destruct Hvol as [Hbad | Heq]; [discriminate |].
              rewrite Heq. rewrite apply_sector_writes_outside.
              ** apply Hout; exact Hnin.
              ** intro Hin. apply page_writes_to_sectors_pgnos in Hin.
                 rewrite map_rev, <- in_rev in Hin. unfold frames_to_ws in Hin.
                 rewrite map_map in Hin. exact (Hnin Hin).
           ++ split; [left; reflexivity |].
              intros _. split; [| reflexivity].
              destruct Hvol as [Hbad | Heq]; [discriminate |].
              rewrite Heq. unfold wal_rec_eval. rewrite apply_wal_chron_frames_to_ws.
              intros q. rewrite apply_page_writes_sectors, apply_writes_chron_rev.
              destruct (in_dec Nat.eq_dec q (map fst (frames_to_ws (wal_committed_prefix (wal_valid_prefix (wr_wal rs0))))))
                as [Hin | Hnin].
              ** apply apply_writes_chron_ext_in; exact Hin.
              ** rewrite !apply_writes_chron_outside; auto.
                 apply Hout. unfold frames_to_ws in Hnin. rewrite map_map in Hnin. exact Hnin.
      * destruct (wr_synced rs) eqn:Esync.
        -- destruct (Hsync eq_refl) as [Hd _]. right. repeat split; auto.
        -- left. split; [exact Hwal | split; [exact Hout | split; [exact Hvol | intros Hbad; rewrite Esync in Hbad; discriminate]]].
    + destruct st; simpl.
      * rewrite Hwal. simpl. right. split; [reflexivity | split; [exact Hd | reflexivity]].
      * rewrite Hvol, Hwal. simpl. right. split; [reflexivity | split; [exact Hd | reflexivity]].
      * destruct (wr_synced rs); right; repeat split; auto.
  - destruct IHHrec as [[Hwal [Hout [Hvol Hsync]]] | [Hwal [Hd Hvol]]].
    + left. unfold wal_rec_crash. simpl. rewrite Hwal.
      split; [reflexivity |].
      split.
      * intros q Hnin. unfold crash_buf_disk. simpl.
        destruct (wr_db_vol rs) as [|w0 wtl] eqn:Evol; [simpl; apply Hout; exact Hnin | simpl].
        destruct Hvol as [Hbad | Heq]; [discriminate |].
        assert (Hnot_vol : ~ In q (map (fun t => fst (fst t)) (w0 :: wtl))).
        { intro Hin. rewrite Heq in Hin. apply page_writes_to_sectors_pgnos in Hin.
          rewrite map_rev, <- in_rev in Hin. unfold frames_to_ws in Hin.
          rewrite map_map in Hin. exact (Hnin Hin). }
        unfold valid_tear_for_buf in H. simpl in H.
        destruct (dco_tear o) as [[[pt hit] st]|].
        -- unfold write_sector. destruct (Nat.eqb q pt) eqn:Eqt.
           ++ apply Nat.eqb_eq in Eqt. subst pt. contradiction.
           ++ rewrite apply_sector_writes_outside; [apply Hout; exact Hnin |].
              intro Hin. exact (Hnot_vol (filter_volatile_subset (w0 :: wtl) (dco_keep o) 0 q Hin)).
        -- rewrite apply_sector_writes_outside; [apply Hout; exact Hnin |].
           intro Hin. exact (Hnot_vol (filter_volatile_subset (w0 :: wtl) (dco_keep o) 0 q Hin)).
      * split; [left; reflexivity |].
        intros Hand. apply andb_true_iff in Hand. destruct Hand as [Hs1 Hs2].
        destruct (wr_db_vol rs); [| discriminate].
        destruct (Hsync Hs1) as [Hd _]. split; [exact Hd | reflexivity].
    + right. unfold wal_rec_crash. simpl. rewrite Hwal. unfold crash_buf_disk. simpl. rewrite Hvol.
      simpl. split; [reflexivity | split; [exact Hd | reflexivity]].
Qed.

Theorem wal_idempotence : forall rs0 rs o,
  wal_rec_reachable rs0 rs ->
  valid_tear_for_buf o (mk_buf_disk (wr_db_dur rs) (wr_db_vol rs)) ->
  db_eq (wal_rec_eval (wal_rec_crash o rs)) (wal_rec_eval rs0).
Proof.
  intros rs0 rs o Hrec Htear.
  assert (Hcr : wal_rec_reachable rs0 (wal_rec_crash o rs)) by (apply WRR_Crash; auto).
  apply wal_rec_invariant in Hcr. unfold wal_rec_inv in Hcr.
  destruct Hcr as [[Hwal [Hout _]] | [Hwal [Hd _]]].
  - unfold wal_rec_eval. rewrite Hwal, !apply_wal_chron_frames_to_ws.
    intros q.
    destruct (in_dec Nat.eq_dec q (map fst (frames_to_ws (wal_committed_prefix (wal_valid_prefix (wr_wal rs0))))))
      as [Hin | Hnin].
    + apply apply_writes_chron_ext_in; exact Hin.
    + rewrite !apply_writes_chron_outside; auto.
      apply Hout. unfold frames_to_ws in Hnin. rewrite map_map in Hnin. exact Hnin.
  - unfold wal_rec_eval. rewrite Hwal. simpl. exact Hd.
Qed.
