% Interactive top-level predicates for the rprolog REPL.
% Loaded only by interactive REPL sessions (never in strict-ISO batch mode).
% Written in pure ISO/IEC 13211-1 syntax so it parses under both --strict-iso
% and --extensions=swi modes.

:- dynamic(portray/1).
:- multifile(portray/1).
:- dynamic('$time_seq'/1).
:- dynamic('$time_mark'/4).

% ============================================================================
% Internal helpers ($-prefixed so the Byrd 6-port debugger hides them)
% ============================================================================

'$repl_member'(X, [X|_]).
'$repl_member'(X, [_|T]) :-
    '$repl_member'(X, T).

'$time_next_id'(Id) :-
    (   retract('$time_seq'(N))
    ->  Id is N + 1
    ;   Id = 1
    ),
    asserta('$time_seq'(Id)).

'$time_set_mark'(Id, I, C, W) :-
    retractall('$time_mark'(Id, _, _, _)),
    asserta('$time_mark'(Id, I, C, W)).

'$time_report'(Id) :-
    '$repl_call'(time_now, [I1, C1, W1]),
    (   clause('$time_mark'(Id, I0, C0, W0), _)
    ->  DI is I1 - I0,
        DC is C1 - C0,
        DW is W1 - W0,
        '$repl_call'(print_time_stats, [DI, DC, DW])
    ;   true
    ).

'$time_exec'(Goal, Id) :-
    '$repl_call'(choice_top, [CpBefore]),
    catch(
        call(Goal),
        Ball,
        (   '$time_report'(Id),
            retractall('$time_mark'(Id, _, _, _)),
            throw(Ball)
        )
    ),
    '$repl_call'(choice_top, [CpAfter]),
    (   CpAfter == CpBefore
    ->  !,
        '$time_report'(Id),
        retractall('$time_mark'(Id, _, _, _))
    ;   '$time_report'(Id),
        (   true
        ;   '$repl_call'(time_now, [IR, CR, WR]),
            '$time_set_mark'(Id, IR, CR, WR),
            fail
        )
    ).
'$time_exec'(_, Id) :-
    '$time_report'(Id),
    retractall('$time_mark'(Id, _, _, _)),
    fail.

% ============================================================================
% Code loading, reloading, listing, and editing (M5)
% ============================================================================

consult(Files) :-
    '$repl_call'(consult, [Files]).

reconsult(Files) :-
    '$repl_call'(reconsult, [Files]).

ensure_loaded(Files) :-
    '$repl_call'(ensure_loaded, [Files]).

load_files(Files) :-
    '$repl_call'(load_files, [Files, []]).

load_files(Files, Options) :-
    '$repl_call'(load_files, [Files, Options]).

use_module(Spec) :-
    '$repl_call'(use_module, [Spec]).

use_module(Spec, Imports) :-
    '$repl_call'(use_module, [Spec, Imports]).

'.'(Head, Tail) :-
    '$repl_call'(consult, [[Head|Tail]]).

make :-
    '$repl_call'(make, []).

listing :-
    '$repl_call'(listing, []).

listing(Spec) :-
    '$repl_call'(listing, [Spec]).

portray_clause(Clause) :-
    '$repl_call'(portray_clause, [Clause]).

portray_clause(Stream, Clause) :-
    '$repl_call'(portray_clause, [Stream, Clause]).

edit :-
    '$repl_call'(edit, []).

edit(Spec) :-
    '$repl_call'(edit, [Spec]).

source_file(File) :-
    '$repl_call'(source_file_list, [Files]),
    '$repl_member'(File, Files).

source_file(Pred, File) :-
    '$repl_call'(source_file_pairs, [Pairs]),
    '$repl_member'(Entry-File, Pairs),
    (   nonvar(Pred),
        Pred = user:Inner,
        Entry \= _:_
    ->  Inner = Entry
    ;   Pred = Entry
    ).

module(Mod) :-
    (   var(Mod)
    ->  '$repl_call'(current_module_out, [Mod])
    ;   '$repl_call'(module, [Mod])
    ).

typein_module(Mod) :-
    '$repl_call'(current_module_out, [Mod]).

% ============================================================================
% Byrd 6-port debugger control (M7)
% ============================================================================

trace :-
    '$repl_call'(trace, []).

notrace :-
    '$repl_call'(notrace, []).

tracing :-
    '$repl_call'(tracing, []).

gtrace :-
    '$repl_call'(gtrace, []).

debug :-
    '$repl_call'(debug, []).

nodebug :-
    '$repl_call'(nodebug, []).

debugging :-
    '$repl_call'(debugging, []).

spy(Spec) :-
    '$repl_call'(spy, [Spec]).

nospy(Spec) :-
    '$repl_call'(nospy, [Spec]).

nospyall :-
    '$repl_call'(nospyall, []).

leash(Spec) :-
    '$repl_call'(leash, [Spec]).

visible(Spec) :-
    '$repl_call'(visible, [Spec]).

% ============================================================================
% Session control, break levels, and shell execution (M8)
% ============================================================================

break :-
    '$repl_call'(break, []).

abort :-
    '$repl_call'(abort, []).

shell :-
    '$repl_call'(shell, []).

shell(Command) :-
    '$repl_call'(shell, [Command]).

shell(Command, Status) :-
    '$repl_call'(shell, [Command, Status]).

% ============================================================================
% Timing, statistics, formatting, directories, protocol, printing, help (M9)
% ============================================================================

time(Goal) :-
    '$time_next_id'(Id),
    '$repl_call'(time_now, [I0, C0, W0]),
    '$time_set_mark'(Id, I0, C0, W0),
    '$time_exec'(Goal, Id).

statistics :-
    '$statistics'.

statistics(Key, Value) :-
    '$statistics'(Key, Value).

format(Fmt, Args) :-
    '$format'(Fmt, Args).

format(Out, Fmt, Args) :-
    '$format'(Out, Fmt, Args).

working_directory(Old, New) :-
    '$working_directory'(Old, New).

pwd :-
    '$pwd'.

cd :-
    '$cd'.

cd(Dir) :-
    '$cd'(Dir).

protocol(File) :-
    '$protocol'(File).

noprotocol :-
    '$noprotocol'.

print(Term) :-
    '$repl_call'(print, [Term]).

print(Stream, Term) :-
    '$repl_call'(print, [Stream, Term]).

print_term(Term, Options) :-
    '$repl_call'(print_term, [Term, Options]).

help :-
    '$repl_call'(help, []).

help(Topic) :-
    '$repl_call'(help_topic, [Topic]).

apropos(Keyword) :-
    '$repl_call'(apropos, [Keyword]).
