% SLG Tabling Runtime Library (Desouter-van Dooren-Schrijvers reset/3 + shift/1)
% Matches every hook emitted by PlTableExpand (expand/table_expand.sml) and
% every $tbl_* primitive in PlBuiltins / PlTabling.
%
% Supports:
%   - Variant tabling with fixpoint worklist completion
%   - Mode-directed answer subsumption (lattice/1, min, max, sum, po/1, first, last)
%   - Well-Founded Semantics (tnot/1, delay lists, simplification, residual programs)
%   - Incremental tabling & lazy IDG re-evaluation

:- module(tabling, [
    '$table_register'/2,
    '$table_call'/3,
    '$idg_dynamic'/2,
    tnot/1,
    tabled_call/1,
    untable/1,
    abolish_all_tables/0,
    abolish_module_tables/1,
    abolish_table_subgoals/1,
    current_table/2,
    call_residual_program/2,
    delays_residual_program/2,
    call_delays/2,
    residual_goals/1,
    op(1150, fx, table),
    op(700, xfx, as)
]).

:- meta_predicate(tnot(0)).
:- meta_predicate(tabled_call(0)).
:- meta_predicate(untable(:)).
:- meta_predicate(abolish_table_subgoals(:)).
:- meta_predicate(current_table(:, -)).
:- meta_predicate(call_residual_program(0, -)).
:- meta_predicate(delays_residual_program(:, -)).
:- meta_predicate(call_delays(0, -)).
:- meta_predicate(residual_goals(-)).

:- dynamic('$tbl_registered'/2).
:- dynamic('$tbl_untabled'/1).
:- dynamic('$tbl_idg_dyn_reg'/2).
:- dynamic('$tbl_entry_meta'/7).
:- dynamic('$tbl_leader_seq'/1).
:- dynamic('$tbl_in_leader'/1).
:- dynamic('$tbl_active_entry'/1).
:- dynamic('$tbl_delay_stack'/1).
:- dynamic('$tbl_scc_entries'/2).
:- dynamic('$tbl_delivered'/4).
:- dynamic('$tbl_progress'/1).
:- dynamic('$tbl_residual_collector'/1).

% ============================================================================
% Registration hooks emitted by PlTableExpand
% ============================================================================

'$table_register'(PI, Spec) :-
    '$db_declare_prop'(PI, tabled),
    (   Spec = table_spec(_Kind, _Modes, Opts),
        '$tbl_member'(incremental, Opts)
    ->  '$db_declare_prop'(PI, incremental)
    ;   true
    ),
    retractall('$tbl_untabled'(PI)),
    retractall('$tbl_registered'(PI, _)),
    assertz('$tbl_registered'(PI, Spec)).

'$idg_dynamic'(PI, Flags) :-
    '$db_declare_prop'(PI, dynamic),
    (   '$tbl_member'(incremental, Flags)
    ->  '$db_declare_prop'(PI, incremental)
    ;   true
    ),
    retractall('$tbl_idg_dyn_reg'(PI, _)),
    assertz('$tbl_idg_dyn_reg'(PI, Flags)).

% ============================================================================
% Main SLG table-call entry point emitted by PlTableExpand
% ============================================================================

'$table_call'(Spec, CallTerm, WorkerTerm) :-
    '$tbl_strip_mod'(CallTerm, user, Mod, RawCall),
    '$tbl_strip_mod'(WorkerTerm, Mod, _WMod, RawWorker),
    RawCall =.. [Name|Args],
    RawWorker =.. [WName|_],
    '$tbl_list_len'(Args, 0, Arity),
    '$tbl_make_pi'(Mod, Name, Arity, PI),
    (   clause('$tbl_untabled'(PI), _)
    ->  '$tbl_build_qual'(Mod, WName, Args, DirectWorker),
        call(DirectWorker)
    ;   (   '$tbl_has_attvar'(Args)
        ->  copy_term(Args, EffArgs),
            AttOuts = [EffArgs-Args]
        ;   EffArgs = Args,
            AttOuts = []
        ),
        '$tbl_parse_spec'(Spec, EffArgs, SubMode, IsIncr, LookupArgs, WorkerArgs, ModeSkelVars, ModeOuts),
        '$tbl_append'(ModeOuts, AttOuts, CallerOuts),
        '$tbl_build_qual'(Mod, WName, WorkerArgs, WorkerCall),
        '$tbl_lookup'(PI, LookupArgs, SubMode, IsIncr, EntryId, LookupVars, Status),
        (   Spec = table_spec(_, none, _)
        ->  SkelVars = LookupVars
        ;   SkelVars = ModeSkelVars
        ),
        '$tbl_record_meta'(EntryId, PI, Mod, Name, LookupArgs, SkelVars, WName, Spec, SubMode, IsIncr),
        '$tbl_record_parent_dep'(EntryId),
        '$tbl_dispatch'(Status, EntryId, WorkerCall, SkelVars, SubMode, CallerOuts)
    ).

'$tbl_dispatch'(complete, EntryId, _WorkerCall, SkelVars, _SubMode, CallerOuts) :-
    !,
    '$tbl_consume_answers'(EntryId, SkelVars, CallerOuts).
'$tbl_dispatch'(invalid, EntryId, WorkerCall, SkelVars, SubMode, CallerOuts) :-
    !,
    (   clause('$tbl_in_leader'(_), _)
    ->  '$tbl_reset_invalid_cluster'(EntryId, _Cluster),
        shift('$tbl_spawn_gen'(EntryId, WorkerCall, SkelVars, SubMode)),
        '$tbl_unify_outs'(CallerOuts)
    ;   '$tbl_reeval_entry'(EntryId),
        '$tbl_consume_answers'(EntryId, SkelVars, CallerOuts)
    ).
'$tbl_dispatch'(active, EntryId, _WorkerCall, SkelVars, _SubMode, CallerOuts) :-
    !,
    shift('$tbl_suspend'(EntryId, SkelVars)),
    '$tbl_unify_outs'(CallerOuts).
'$tbl_dispatch'(fresh, EntryId, WorkerCall, SkelVars, SubMode, CallerOuts) :-
    (   clause('$tbl_in_leader'(_), _)
    ->  shift('$tbl_spawn_gen'(EntryId, WorkerCall, SkelVars, SubMode)),
        '$tbl_unify_outs'(CallerOuts)
    ;   copy_term(WorkerCall-SkelVars, GenWorker-GenSkel),
        '$tbl_drive_leader'(EntryId, GenWorker, GenSkel, SubMode),
        '$tbl_consume_answers'(EntryId, SkelVars, CallerOuts)
    ).

% ============================================================================
% Desouter-van Dooren-Schrijvers reset/3 + shift/1 worklist driver
% ============================================================================

'$tbl_alloc_leader'(LeaderId) :-
    (   retract('$tbl_leader_seq'(N))
    ->  true
    ;   N = 1
    ),
    N1 is N + 1,
    asserta('$tbl_leader_seq'(N1)),
    LeaderId = N.

'$tbl_drive_leader'(RootId, RootWorker, RootSkel, RootSub) :-
    '$tbl_alloc_leader'(LeaderId),
    asserta('$tbl_in_leader'(LeaderId)),
    assertz('$tbl_scc_entries'(LeaderId, RootId)),
    catch(
        (   '$tbl_run_generator'(LeaderId, RootId, RootWorker, RootSkel, RootSub),
            '$tbl_fixpoint'(LeaderId),
            findall(EId, clause('$tbl_scc_entries'(LeaderId, EId), _), SccIds),
            '$tbl_complete_scc'(SccIds),
            '$tbl_cleanup_leader'(LeaderId)
        ),
        Ball,
        (   '$tbl_cleanup_leader'(LeaderId),
            throw(Ball)
        )
    ).

'$tbl_cleanup_leader'(LeaderId) :-
    retractall('$tbl_in_leader'(LeaderId)),
    retractall('$tbl_scc_entries'(LeaderId, _)),
    retractall('$tbl_delivered'(LeaderId, _, _, _)),
    retractall('$tbl_progress'(LeaderId)).

'$tbl_add_scc_entry'(LeaderId, EntryId) :-
    (   clause('$tbl_scc_entries'(LeaderId, EntryId), _)
    ->  true
    ;   assertz('$tbl_scc_entries'(LeaderId, EntryId))
    ).

'$tbl_run_generator'(LeaderId, EntryId, WorkerCall, SkelVars, SubMode) :-
    '$tbl_set_status'(EntryId, active),
    '$tbl_add_scc_entry'(LeaderId, EntryId),
    asserta('$tbl_active_entry'(EntryId)),
    asserta('$tbl_delay_stack'([])),
    catch(
        (   (   reset(call(WorkerCall), Ball, Cont),
                (   Cont == 0
                ->  '$tbl_current_delays'(Delays),
                    '$tbl_commit_answer'(EntryId, SkelVars, Delays, SubMode, _Res),
                    fail
                ;   '$tbl_handle_shift'(LeaderId, EntryId, SkelVars, SubMode, Ball, Cont),
                    fail
                )
            ;   true
            ),
            '$tbl_pop_eval_ctx'
        ),
        Err,
        (   '$tbl_pop_eval_ctx',
            throw(Err)
        )
    ).

'$tbl_pop_eval_ctx' :-
    (   retract('$tbl_delay_stack'(_)) -> true ; true ),
    (   retract('$tbl_active_entry'(_)) -> true ; true ).

'$tbl_handle_shift'(_LeaderId, OwnerId, OwnerSkel, OwnerSub, '$tbl_suspend'(TargetId, TargetVars), Cont) :-
    !,
    '$tbl_current_delays'(Delays),
    '$tbl_add_consumer'(TargetId, Cont, TargetVars, Delays, owner(OwnerId, OwnerSkel, OwnerSub)).
'$tbl_handle_shift'(LeaderId, OwnerId, OwnerSkel, OwnerSub,
                    '$tbl_spawn_gen'(ChildId, ChildWorker, ChildSkel, ChildSub), Cont) :-
    !,
    '$tbl_current_delays'(Delays),
    '$tbl_add_consumer'(ChildId, Cont, ChildSkel, Delays, owner(OwnerId, OwnerSkel, OwnerSub)),
    '$tbl_status'(ChildId, St),
    (   St == fresh
    ->  copy_term(ChildWorker-ChildSkel, GenWorker-GenSkel),
        '$tbl_run_generator'(LeaderId, ChildId, GenWorker, GenSkel, ChildSub)
    ;   true
    ).

'$tbl_fixpoint'(LeaderId) :-
    retractall('$tbl_progress'(LeaderId)),
    findall(EId, clause('$tbl_scc_entries'(LeaderId, EId), _), SccIds),
    '$tbl_fixpoint_entries'(SccIds, LeaderId),
    (   clause('$tbl_progress'(LeaderId), _)
    ->  '$tbl_fixpoint'(LeaderId)
    ;   true
    ).

'$tbl_fixpoint_entries'([], _LeaderId).
'$tbl_fixpoint_entries'([TargetId|Rest], LeaderId) :-
    '$tbl_consumers'(TargetId, Consumers),
    '$tbl_answers'(TargetId, Answers),
    '$tbl_feed_consumers'(Consumers, 0, TargetId, Answers, LeaderId),
    '$tbl_fixpoint_entries'(Rest, LeaderId).

'$tbl_feed_consumers'([], _CIdx, _TargetId, _Answers, _LeaderId).
'$tbl_feed_consumers'([consumer(Cont, TargetVars, DelayCtx, _NextIdx, OwnerMeta)|Cs], CIdx, TargetId, Answers, LeaderId) :-
    '$tbl_feed_answers'(Answers, CIdx, TargetId, Cont, TargetVars, DelayCtx, OwnerMeta, LeaderId),
    CIdx1 is CIdx + 1,
    '$tbl_feed_consumers'(Cs, CIdx1, TargetId, Answers, LeaderId).

'$tbl_feed_answers'([], _CIdx, _TargetId, _Cont, _TargetVars, _DelayCtx, _OwnerMeta, _LeaderId).
'$tbl_feed_answers'([ans(AnsIdx, AnsSkel, AnsDLs)|As], CIdx, TargetId, Cont, TargetVars, DelayCtx, OwnerMeta, LeaderId) :-
    (   clause('$tbl_delivered'(LeaderId, TargetId, CIdx, AnsIdx), _)
    ->  true
    ;   assertz('$tbl_delivered'(LeaderId, TargetId, CIdx, AnsIdx)),
        assertz('$tbl_progress'(LeaderId)),
        '$tbl_resume_consumer'(LeaderId, TargetId, Cont, TargetVars, DelayCtx, OwnerMeta, AnsIdx, AnsSkel, AnsDLs)
    ),
    '$tbl_feed_answers'(As, CIdx, TargetId, Cont, TargetVars, DelayCtx, OwnerMeta, LeaderId).

'$tbl_resume_consumer'(LeaderId, TargetId, Cont, TargetVars, DelayCtx, OwnerMeta, AnsIdx, AnsSkel, AnsDLs) :-
    (   OwnerMeta = owner(OwnerId, OwnerSkel, OwnerSub)
    ->  true
    ;   OwnerId = TargetId, OwnerSkel = TargetVars, OwnerSub = variant
    ),
    (   AnsDLs == [[]]
    ->  NextDelays = DelayCtx
    ;   NextDelays = [pos(TargetId, AnsIdx)|DelayCtx]
    ),
    asserta('$tbl_active_entry'(OwnerId)),
    asserta('$tbl_delay_stack'(NextDelays)),
    catch(
        (   (   reset(('$tbl_apply_answer'(TargetVars, AnsSkel), call_continuation(Cont)), Ball2, Cont2),
                (   Cont2 == 0
                ->  '$tbl_current_delays'(Delays2),
                    '$tbl_commit_answer'(OwnerId, OwnerSkel, Delays2, OwnerSub, _Res2),
                    fail
                ;   '$tbl_handle_shift'(LeaderId, OwnerId, OwnerSkel, OwnerSub, Ball2, Cont2),
                    fail
                )
            ;   true
            ),
            '$tbl_pop_eval_ctx'
        ),
        Err,
        (   '$tbl_pop_eval_ctx',
            throw(Err)
        )
    ).

% ============================================================================
% Answer insertion with mode-directed subsumption (lattice/po/min/max/sum/...)
% ============================================================================

'$tbl_commit_answer'(EntryId, SkelVars, Delays, SubMode, Result) :-
    (   '$tbl_has_attvar'(SkelVars)
    ->  attvar:copy_term(SkelVars, CleanSkel, AttrGoals),
        StoreSkel = ['$tbl_att_ans'(CleanSkel, AttrGoals)]
    ;   StoreSkel = SkelVars
    ),
    '$tbl_add_answer'(EntryId, StoreSkel, Delays, Res0),
    (   Res0 = needs_join(AnsIdx, OldVal, NewVal, JoinPI)
    ->  '$tbl_eval_subsumption_join'(SubMode, JoinPI, OldVal, NewVal, Joined),
        (   Joined == OldVal
        ->  Result = dup(AnsIdx)
        ;   '$tbl_replace_last'(StoreSkel, Joined, NewSkel),
            '$tbl_update_answer'(EntryId, AnsIdx, NewSkel, Delays, UpdRes),
            (   UpdRes == updated
            ->  Result = updated(AnsIdx)
            ;   Result = UpdRes
            )
        )
    ;   Result = Res0
    ),
    (   ( Result = updated(UpdIdx) ; Result = upgraded(UpdIdx) )
    ->  retractall('$tbl_delivered'(_, EntryId, _, UpdIdx))
    ;   true
    ).

'$tbl_eval_subsumption_join'(lattice(_), JoinPI, OldVal, NewVal, Joined) :-
    !,
    '$tbl_pi_to_call'(JoinPI, [OldVal, NewVal, Joined], Goal),
    call(Goal).
'$tbl_eval_subsumption_join'(po(_), PoPI, OldVal, NewVal, Winner) :-
    !,
    '$tbl_pi_to_call'(PoPI, [NewVal, OldVal], Goal),
    (   call(Goal)
    ->  Winner = NewVal
    ;   Winner = OldVal
    ).
'$tbl_eval_subsumption_join'(_Other, _PI, _OldVal, NewVal, NewVal).

'$tbl_pi_to_call'(Mod:(Name/_Ar), Args, Mod:Inner) :-
    !,
    Inner =.. [Name|Args].
'$tbl_pi_to_call'(Name/_Ar, Args, Goal) :-
    Goal =.. [Name|Args].

'$tbl_replace_last'([_], NewLast, [NewLast]) :- !.
'$tbl_replace_last'([H|T], NewLast, [H|T2]) :-
    '$tbl_replace_last'(T, NewLast, T2).

% ============================================================================
% Answer consumption and WFS delay context propagation
% ============================================================================

'$tbl_consume_answers'(EntryId, SkelVars, CallerOuts) :-
    '$tbl_answers'(EntryId, Answers),
    '$tbl_member'(ans(AnsIdx, AnsSkel, DelayLists), Answers),
    '$tbl_apply_answer'(SkelVars, AnsSkel),
    '$tbl_unify_outs'(CallerOuts),
    (   DelayLists == [[]]
    ->  true
    ;   '$tbl_push_delay_lit'(pos(EntryId, AnsIdx))
    ).

'$tbl_apply_answer'(SkelVars, ['$tbl_att_ans'(CleanSkel, AttrGoals)]) :-
    !,
    SkelVars = CleanSkel,
    '$tbl_call_goals'(AttrGoals).
'$tbl_apply_answer'(SkelVars, AnsSkel) :-
    SkelVars = AnsSkel.

'$tbl_has_attvar'(Term) :-
    term_variables(Term, Vars),
    '$tbl_list_has_attvar'(Vars).

'$tbl_list_has_attvar'([V|Vs]) :-
    (   attvar(V)
    ->  true
    ;   '$tbl_list_has_attvar'(Vs)
    ).

'$tbl_call_goals'([]).
'$tbl_call_goals'([G|Gs]) :-
    '$tbl_call_one_goal'(G),
    '$tbl_call_goals'(Gs).

'$tbl_call_one_goal'(put_attr(V, M, Val)) :-
    !,
    put_attr(V, M, Val).
'$tbl_call_one_goal'(_:put_attr(V, M, Val)) :-
    !,
    put_attr(V, M, Val).
'$tbl_call_one_goal'(M:Inner) :-
    !,
    call(M:Inner).
'$tbl_call_one_goal'(dif(X, Y)) :-
    !,
    call(coroutining:dif(X, Y)).
'$tbl_call_one_goal'(freeze(V, Goal)) :-
    !,
    call(coroutining:freeze(V, Goal)).
'$tbl_call_one_goal'(when(C, Goal)) :-
    !,
    call(coroutining:when(C, Goal)).
'$tbl_call_one_goal'(G) :-
    call(user:G).

'$tbl_current_delays'(Delays) :-
    (   clause('$tbl_delay_stack'(Ds), _)
    ->  Delays = Ds
    ;   Delays = []
    ).

'$tbl_push_delay_lit'(Lit) :-
    (   retract('$tbl_delay_stack'(Ds))
    ->  (   '$tbl_member'(Lit, Ds)
        ->  asserta('$tbl_delay_stack'(Ds))
        ;   (   asserta('$tbl_delay_stack'([Lit|Ds]))
            ;   ( retract('$tbl_delay_stack'(_)) -> true ; true ),
                asserta('$tbl_delay_stack'(Ds)),
                fail
            )
        )
    ;   (   asserta('$tbl_delay_stack'([Lit]))
        ;   ( retract('$tbl_delay_stack'(_)) -> true ; true ),
            fail
        )
    ).

'$tbl_record_parent_dep'(ChildId) :-
    (   clause('$tbl_active_entry'(ParentId), _)
    ->  '$tbl_record_dep_entry'(ParentId, ChildId)
    ;   true
    ).

% ============================================================================
% Well-Founded Semantics: tnot/1 and residual program inspection
% ============================================================================

tnot(Goal) :-
    '$tbl_ensure_evaluated'(Goal, EntryId),
    '$tbl_record_parent_dep'(EntryId),
    '$tbl_status'(EntryId, Status),
    '$tbl_answers'(EntryId, Answers),
    (   '$tbl_has_unconditional'(Answers)
    ->  fail
    ;   Status == complete, Answers == []
    ->  true
    ;   '$tbl_push_delay_lit'(neg(EntryId))
    ).

'$tbl_ensure_evaluated'(Goal, EntryId) :-
    '$tbl_strip_mod'(Goal, user, Mod, RawGoal),
    RawGoal =.. [Name|Args],
    '$tbl_list_len'(Args, 0, Arity),
    '$tbl_make_pi'(Mod, Name, Arity, PI),
    (   '$tbl_lookup_existing_id'(PI, Args, ExistingId)
    ->  EntryId = ExistingId,
        '$tbl_status'(EntryId, St),
        (   St == invalid
        ->  (   clause('$tbl_in_leader'(_), _)
            ->  '$tbl_reset_invalid_cluster'(EntryId, _Cluster),
                '$tbl_eval_goal_silently'(Goal)
            ;   '$tbl_reeval_entry'(EntryId)
            )
        ;   St == fresh
        ->  '$tbl_eval_goal_silently'(Goal)
        ;   true
        )
    ;   '$tbl_eval_goal_silently'(Goal),
        (   '$tbl_lookup_existing_id'(PI, Args, FoundId)
        ->  EntryId = FoundId
        ;   '$tbl_lookup'(PI, Args, variant, false, EntryId, _Vars, _St2),
            '$tbl_set_status'(EntryId, complete)
        )
    ).

'$tbl_eval_goal_silently'(Goal) :-
    (   copy_term(Goal, GCopy),
        call(GCopy),
        fail
    ;   true
    ).

'$tbl_has_unconditional'([ans(_, _, [[]])|_]) :- !.
'$tbl_has_unconditional'([_|Rest]) :-
    '$tbl_has_unconditional'(Rest).

call_delays(Goal, Delays) :-
    '$tbl_call_delays'(Goal, Delays).

'$tbl_call_delays'(Goal, Delays) :-
    asserta('$tbl_delay_stack'([])),
    catch(
        (   call(Goal),
            (   retract('$tbl_delay_stack'(Lits))
            ->  true
            ;   Lits = []
            ),
            (   '$tbl_format_delay_conj'(Lits, Delays)
            ;   asserta('$tbl_delay_stack'(Lits)),
                fail
            )
        ;   ( retract('$tbl_delay_stack'(_)) -> true ; true ),
            fail
        ),
        Ball,
        (   ( retract('$tbl_delay_stack'(_)) -> true ; true ),
            throw(Ball)
        )
    ).

call_residual_program(Goal, Clauses) :-
    '$tbl_call_delays'(Goal, Delays),
    '$tbl_delays_residual_program'(Delays, user, Clauses).

delays_residual_program(Delays, Clauses) :-
    '$tbl_delays_residual_program'(Delays, user, Clauses).

'$tbl_delays_residual_program'(Delays, DefMod, Clauses) :-
    '$tbl_collect_delay_entries'(Delays, DefMod, [], EntryIds),
    '$tbl_collect_residuals'(EntryIds, [], Clauses).

'$tbl_collect_delay_entries'(Term, DefMod, Acc, Out) :-
    (   var(Term)
    ->  Out = Acc
    ;   Term == true
    ->  Out = Acc
    ;   Term = M:Inner, atom(M)
    ->  '$tbl_collect_delay_entries'(Inner, M, Acc, Out)
    ;   Term = (A, B)
    ->  '$tbl_collect_delay_entries'(A, DefMod, Acc, Acc1),
        '$tbl_collect_delay_entries'(B, DefMod, Acc1, Out)
    ;   Term = tnot(G)
    ->  '$tbl_collect_delay_entries'(G, DefMod, Acc, Out)
    ;   callable(Term)
    ->  Term =.. [Name|Args],
        '$tbl_list_len'(Args, 0, Arity),
        '$tbl_make_pi'(DefMod, Name, Arity, PI),
        (   (   '$tbl_lookup_existing_id'(PI, Args, Id)
            ;   '$tbl_lookup_matching_id'(PI, Args, Id)
            ),
            \+ '$tbl_member'(Id, Acc)
        ->  Out = [Id|Acc]
        ;   Out = Acc
        )
    ;   Out = Acc
    ).

'$tbl_collect_residuals'([], Acc, Acc).
'$tbl_collect_residuals'([Id|Ids], Acc, Out) :-
    '$tbl_call_residual_program'(Id, RawRes),
    '$tbl_format_residuals'(RawRes, Acc, Acc1),
    '$tbl_collect_residuals'(Ids, Acc1, Out).

'$tbl_format_residuals'([], Acc, Acc).
'$tbl_format_residuals'([residual(EId, PI, CallSkel, AnsIdx, AnsSkel, DelayLists)|Rest], Acc, Out) :-
    (   '$tbl_entry_answer_term'(EId, AnsIdx, Head)
    ->  true
    ;   copy_term(CallSkel, CallCopy),
        term_variables(CallCopy, CallVars),
        (   AnsSkel = ['$tbl_att_ans'(CleanSkel, _)]
        ->  ( CallVars = CleanSkel -> true ; true )
        ;   ( CallVars = AnsSkel -> true ; true )
        ),
        '$tbl_build_head_from_pi'(PI, CallCopy, Head)
    ),
    '$tbl_expand_residual_dls'(DelayLists, Head, Acc, Acc1),
    '$tbl_format_residuals'(Rest, Acc1, Out).

'$tbl_expand_residual_dls'([], _Head, Acc, Acc).
'$tbl_expand_residual_dls'([DL|DLs], Head, Acc, Out) :-
    '$tbl_format_delay_conj'(DL, Body),
    Clause = (Head :- Body),
    (   '$tbl_member'(Clause, Acc)
    ->  Acc1 = Acc
    ;   '$tbl_append'(Acc, [Clause], Acc1)
    ),
    '$tbl_expand_residual_dls'(DLs, Head, Acc1, Out).

residual_goals(Goals) :-
    (   nonvar(Goals), Goals = _:RawGoals
    ->  '$tbl_residual_goals_inner'(RawGoals)
    ;   '$tbl_residual_goals_inner'(Goals)
    ).

'$tbl_residual_goals_inner'(Goals) :-
    (   var(Goals)
    ->  '$tbl_current_delays'(Lits),
        '$tbl_format_delay_list'(Lits, Goals)
    ;   assertz('$tbl_residual_collector'(Goals))
    ).

% ============================================================================
% Incremental re-evaluation helper (used by tabling & library(increval))
% ============================================================================

'$tbl_collect_invalid_cluster'([], _Visited, Acc, Acc).
'$tbl_collect_invalid_cluster'([Id|Queue], Visited, Acc, Out) :-
    (   '$tbl_member'(Id, Visited)
    ->  '$tbl_collect_invalid_cluster'(Queue, Visited, Acc, Out)
    ;   Visited1 = [Id|Visited],
        (   '$tbl_is_invalid'(Id)
        ->  '$tbl_directly_depends'(Id, _DepPis, DepEntries),
            '$tbl_append'(Queue, DepEntries, Queue1),
            '$tbl_append'(Acc, [Id], Acc1),
            '$tbl_collect_invalid_cluster'(Queue1, Visited1, Acc1, Out)
        ;   '$tbl_collect_invalid_cluster'(Queue, Visited1, Acc, Out)
        )
    ).

'$tbl_reset_invalid_cluster'(EntryId, Cluster) :-
    '$tbl_collect_invalid_cluster'([EntryId], [], [], Cluster),
    '$tbl_begin_reeval_list'(Cluster).

'$tbl_begin_reeval_list'([]).
'$tbl_begin_reeval_list'([Id|Ids]) :-
    '$tbl_begin_reeval'(Id),
    '$tbl_set_status'(Id, fresh),
    '$tbl_begin_reeval_list'(Ids).

'$tbl_reeval_entry'(EntryId) :-
    (   '$tbl_is_invalid'(EntryId)
    ->  '$tbl_reset_invalid_cluster'(EntryId, Cluster),
        '$tbl_reeval_drive_list'(Cluster),
        '$tbl_finish_reeval_list'(Cluster)
    ;   true
    ).

'$tbl_reeval_drive_list'([]).
'$tbl_reeval_drive_list'([Id|Ids]) :-
    '$tbl_status'(Id, St),
    (   St == fresh
    ->  '$tbl_reeval_drive_one'(Id)
    ;   true
    ),
    '$tbl_reeval_drive_list'(Ids).

'$tbl_reeval_drive_one'(EntryId) :-
    (   clause('$tbl_entry_meta'(EntryId, _PI, Mod, _Name, LookupArgs, _SkelVars,
                                 info(WName, Spec, SubMode, _IsIncr)), _)
    ->  copy_term(LookupArgs, FreshArgs),
        '$tbl_parse_spec'(Spec, FreshArgs, _SM, _Inc, _LArgs, WorkerArgs, ModeSkel, _Outs),
        (   Spec = table_spec(_, none, _)
        ->  term_variables(FreshArgs, FreshSkel)
        ;   FreshSkel = ModeSkel
        ),
        '$tbl_build_qual'(Mod, WName, WorkerArgs, WorkerCall),
        '$tbl_drive_leader'(EntryId, WorkerCall, FreshSkel, SubMode)
    ;   '$tbl_set_status'(EntryId, complete)
    ).

'$tbl_finish_reeval_list'([]).
'$tbl_finish_reeval_list'([Id|Ids]) :-
    '$tbl_finish_reeval'(Id, _Changed),
    '$tbl_finish_reeval_list'(Ids).

% ============================================================================
% Table management & introspection predicates
% ============================================================================

tabled_call(Goal) :-
    '$table_call'(table_spec(variant, none, []),
                  tabling:tabled_call(Goal),
                  tabling:'$tabled_call_worker'(Goal)).

'$tabled_call_worker'(Goal) :-
    call(Goal).

untable(PI) :-
    '$tbl_strip_pi'(PI, user, Mod, Name, Arity),
    '$tbl_make_pi'(Mod, Name, Arity, NormPI),
    retractall('$tbl_registered'(NormPI, _)),
    retractall('$tbl_untabled'(NormPI)),
    assertz('$tbl_untabled'(NormPI)),
    '$tbl_fresh_vars'(Arity, FreshArgs),
    '$tbl_abolish_subgoals'(NormPI, FreshArgs, _Count),
    retractall('$tbl_entry_meta'(_, NormPI, _, _, _, _, _)).

abolish_all_tables :-
    '$tbl_abolish_all',
    retractall('$tbl_entry_meta'(_, _, _, _, _, _, _)).

abolish_module_tables(Mod) :-
    (   atom(Mod)
    ->  '$tbl_abolish_module'(Mod),
        retractall('$tbl_entry_meta'(_, _, Mod, _, _, _, _))
    ;   throw(error(type_error(atom, Mod), 'abolish_module_tables/1'))
    ).

abolish_table_subgoals(Goal) :-
    '$tbl_strip_mod'(Goal, user, Mod, RawGoal),
    RawGoal =.. [Name|Args],
    '$tbl_list_len'(Args, 0, Arity),
    '$tbl_make_pi'(Mod, Name, Arity, PI),
    '$tbl_abolish_subgoals'(PI, Args, _Count),
    '$tbl_prune_meta_matching'(PI, Args).

'$tbl_prune_meta_matching'(PI, PatArgs) :-
    (   clause('$tbl_entry_meta'(Id, PI, _M, _N, StoredArgs, _SV, _Info), _),
        \+ \+ (StoredArgs = PatArgs),
        retract('$tbl_entry_meta'(Id, PI, _, _, _, _, _)),
        fail
    ;   true
    ).

current_table(Variant, Trie) :-
    (   nonvar(Variant), Variant = _:_
    ->  '$tbl_strip_mod_var'(Variant, ReqMod, ReqInner),
        clause('$tbl_entry_meta'(EntryId, _PI, EntryMod, Name, StoredArgs, _SkelVars, _Info), _),
        ReqMod = EntryMod,
        copy_term(StoredArgs, ArgsCopy),
        RawTerm =.. [Name|ArgsCopy],
        ReqInner = RawTerm,
        Trie = '$table'(EntryId)
    ;   clause('$tbl_entry_meta'(EntryId, PI, _EntryMod, _Name, StoredArgs, _SkelVars, _Info), _),
        copy_term(StoredArgs, ArgsCopy),
        '$tbl_build_head_from_pi'(PI, ArgsCopy, CallTerm),
        Variant = CallTerm,
        Trie = '$table'(EntryId)
    ).

'$tbl_strip_mod_var'(_M:Inner, Mod, Raw) :-
    nonvar(Inner), Inner = _:_,
    !,
    '$tbl_strip_mod_var'(Inner, Mod, Raw).
'$tbl_strip_mod_var'(M:Inner, M, Inner).

% ============================================================================
% Metadata & formatting helpers (shared with library(tables) & library(increval))
% ============================================================================

'$tbl_record_meta'(EntryId, PI, Mod, Name, LookupArgs, SkelVars, WName, Spec, SubMode, IsIncr) :-
    (   clause('$tbl_entry_meta'(EntryId, _, _, _, _, _, _), _)
    ->  true
    ;   copy_term(LookupArgs-SkelVars, ArgsCopy-SkelCopy),
        assertz('$tbl_entry_meta'(EntryId, PI, Mod, Name, ArgsCopy, SkelCopy,
                                  info(WName, Spec, SubMode, IsIncr)))
    ).

'$tbl_entry_call_term'(EntryId, CallTerm) :-
    clause('$tbl_entry_meta'(EntryId, PI, _Mod, _Name, StoredArgs, _SV, _Info), _),
    copy_term(StoredArgs, ArgsCopy),
    '$tbl_build_head_from_pi'(PI, ArgsCopy, CallTerm).

'$tbl_entry_answer_term'(EntryId, AnsIdx, Term) :-
    clause('$tbl_entry_meta'(EntryId, PI, _Mod, _Name, StoredArgs, StoredSkel, _Info), _),
    copy_term(StoredArgs-StoredSkel, ArgsCopy-SkelCopy),
    (   '$tbl_answers'(EntryId, Answers),
        '$tbl_member'(ans(AnsIdx, AnsSkel, _DLs), Answers)
    ->  (   AnsSkel = ['$tbl_att_ans'(CleanSkel, _)]
        ->  ( SkelCopy = CleanSkel -> true ; true )
        ;   ( SkelCopy = AnsSkel -> true ; true )
        )
    ;   true
    ),
    '$tbl_build_head_from_pi'(PI, ArgsCopy, Term).

'$tbl_entry_is_incremental'(EntryId) :-
    clause('$tbl_entry_meta'(EntryId, _PI, _Mod, _Name, _Args, _SV, info(_WN, _Sp, _SM, true)), _).

'$tbl_lookup_existing_id'(PI, Args, EntryId) :-
    clause('$tbl_entry_meta'(EntryId, PI, _Mod, _Name, StoredArgs, _SV, _Info), _),
    Args =@= StoredArgs,
    !.

'$tbl_lookup_matching_id'(PI, Args, EntryId) :-
    clause('$tbl_entry_meta'(EntryId, PI, _Mod, _Name, StoredArgs, _SV, _Info), _),
    \+ \+ (StoredArgs = Args),
    !.

'$tbl_format_delay_lit'(pos(EId, AnsIdx), Term) :-
    (   '$tbl_entry_answer_term'(EId, AnsIdx, Term)
    ->  true
    ;   '$tbl_entry_call_term'(EId, Term)
    ->  true
    ;   Term = '$table_entry'(EId)
    ).
'$tbl_format_delay_lit'(neg(EId), tnot(Term)) :-
    (   '$tbl_entry_call_term'(EId, Term)
    ->  true
    ;   Term = '$table_entry'(EId)
    ).

'$tbl_format_delay_list'([], []).
'$tbl_format_delay_list'([Lit|Rest], [T|Ts]) :-
    '$tbl_format_delay_lit'(Lit, T),
    '$tbl_format_delay_list'(Rest, Ts).

'$tbl_format_delay_lists'([], []).
'$tbl_format_delay_lists'([DL|DLs], [FDL|FDLs]) :-
    '$tbl_format_delay_list'(DL, FDL),
    '$tbl_format_delay_lists'(DLs, FDLs).

'$tbl_format_delay_conj'([], true) :- !.
'$tbl_format_delay_conj'([Lit], Term) :-
    !,
    '$tbl_format_delay_lit'(Lit, Term).
'$tbl_format_delay_conj'([Lit|Rest], (Term, More)) :-
    '$tbl_format_delay_lit'(Lit, Term),
    '$tbl_format_delay_conj'(Rest, More).

'$tbl_build_head_from_pi'(Mod:(Name/_Ar), Args, Mod:Head) :-
    !,
    Head =.. [Name|Args].
'$tbl_build_head_from_pi'(Name/_Ar, Args, Head) :-
    Head =.. [Name|Args].

% ============================================================================
% Mode & spec parsing helpers
% ============================================================================

'$tbl_parse_spec'(table_spec(_Kind, ModesTerm, Opts), Args,
                  SubMode, IsIncr, LookupArgs, WorkerArgs, ModeSkelVars, CallerOuts) :-
    (   '$tbl_member'(incremental, Opts)
    ->  IsIncr = true
    ;   IsIncr = false
    ),
    (   ModesTerm == none
    ->  SubMode = variant,
        LookupArgs = Args,
        WorkerArgs = Args,
        ModeSkelVars = [],
        CallerOuts = []
    ;   ModesTerm = modes(Modes),
        '$tbl_split_modes'(Modes, Args, variant, SubMode, LookupArgs, WorkerArgs,
                           IndexArgs, [], AggVars, CallerOuts),
        term_variables(IndexArgs, PrefixVars),
        '$tbl_append'(PrefixVars, AggVars, ModeSkelVars)
    ).

'$tbl_split_modes'([], [], Sub, Sub, [], [], [], Agg, Agg, []).
'$tbl_split_modes'([index|Ms], [A|As], Sub0, Sub, [A|LAs], [A|WAs], [A|IdxAs], Agg0, Agg, Outs) :-
    !,
    '$tbl_split_modes'(Ms, As, Sub0, Sub, LAs, WAs, IdxAs, Agg0, Agg, Outs).
'$tbl_split_modes'([out|Ms], [A|As], Sub0, Sub, [V|LAs], [V|WAs], IdxAs, Agg0, Agg, [V-A|Outs]) :-
    !,
    (   Sub0 == variant
    ->  Sub1 = first
    ;   Sub1 = Sub0
    ),
    '$tbl_append'(Agg0, [V], Agg1),
    '$tbl_split_modes'(Ms, As, Sub1, Sub, LAs, WAs, IdxAs, Agg1, Agg, Outs).
'$tbl_split_modes'([AggMode|Ms], [A|As], _Sub0, Sub, [V|LAs], [V|WAs], IdxAs, Agg0, Agg, [V-A|Outs]) :-
    '$tbl_append'(Agg0, [V], Agg1),
    '$tbl_split_modes'(Ms, As, AggMode, Sub, LAs, WAs, IdxAs, Agg1, Agg, Outs).

'$tbl_unify_outs'([]).
'$tbl_unify_outs'([V-A|Rest]) :-
    V = A,
    '$tbl_unify_outs'(Rest).

'$tbl_strip_mod'(M:Inner, _Def, Mod, Raw) :-
    atom(M),
    !,
    '$tbl_strip_mod'(Inner, M, Mod, Raw).
'$tbl_strip_mod'(Term, Def, Def, Term).

'$tbl_strip_pi'(M:Inner, _Def, Mod, Name, Arity) :-
    atom(M),
    !,
    '$tbl_strip_pi'(Inner, M, Mod, Name, Arity).
'$tbl_strip_pi'(Name/Arity, Def, Def, Name, Arity) :- !.
'$tbl_strip_pi'(Name//Arity0, Def, Def, Name, Arity) :-
    Arity is Arity0 + 2.

'$tbl_make_pi'(user, Name, Arity, Name/Arity) :- !.
'$tbl_make_pi'(Mod, Name, Arity, Mod:Name/Arity).

'$tbl_build_qual'(Mod, Name, Args, Mod:Goal) :-
    Goal =.. [Name|Args].

'$tbl_fresh_vars'(0, []) :- !.
'$tbl_fresh_vars'(N, [_|Vs]) :-
    N > 0,
    N1 is N - 1,
    '$tbl_fresh_vars'(N1, Vs).

'$tbl_list_len'([], N, N).
'$tbl_list_len'([_|T], N0, N) :-
    N1 is N0 + 1,
    '$tbl_list_len'(T, N1, N).

'$tbl_member'(X, [X|_]).
'$tbl_member'(X, [_|T]) :-
    '$tbl_member'(X, T).

'$tbl_append'([], Ys, Ys).
'$tbl_append'([X|Xs], Ys, [X|Zs]) :-
    '$tbl_append'(Xs, Ys, Zs).
