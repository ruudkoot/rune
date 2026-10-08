#!/bin/sh
# measure.sh -- regenerate measure.md from the specimen files by counting.
#
# POSIX sh and awk only.  Run it from anywhere:
#
#     sh spec/specimens/measure.sh
#
# It writes spec/specimens/measure.md: one table with a row per specimen
# and a column per count, a breakdown table that says how each number was
# obtained, and a last line naming the command and the date.  Where the
# measure-*.md files give a reading rather than a count (how fresh names
# read, the typesetting of rules 15 and 54, whether the specimen ran, the
# headroom cost) the table names the section instead of a number.
#
# The counting rules, per specimen, are the awk programs below; each is
# headed by a comment that states the rule in words.  The fragment N (the
# 88 rules) is read off the `rule` headers of N-H1.rs, the reference
# specimen, so that the specimens which carry rules outside N beside them
# (Twelf, Makam, alpha-Prolog, Redex, the HaMLet-style SML) can be split.

set -e
cd "$(dirname "$0")"
OUT=measure.md

NLIST=$(awk '/^rule /{printf "%s ", $2}' N-H1.rs)

# Every awk program prints lines "key<TAB>value<TAB>how".  The keys
# lines, ruletext, rules, perrule, sites, builtins fill the main table;
# every key goes into the breakdown.

# ---------------------------------------------------------------------
# N-H1.rs: rule text = the lines of a `rule` block between the header and
# the end of the block (a blank line, a line at column 0, or a `comment`),
# without the line of dashes.  Annotation sites = the lines of the
# `execution` and `reading` sections (mode, premise, equality, convention,
# reading).  Builtins = the `builtin` markers of the `define` section.
# ---------------------------------------------------------------------
measure_h1() {
awk '
/^rule /            { rules++; inrule = 1; next }
inrule && /^  comment/ { inrule = 0; next }
inrule && (/^[^ ]/ || /^[ \t]*$/) { inrule = 0 }
inrule && /^[ \t]*-+[ \t]*$/ { next }
inrule              { rl++ }
/^define /          { if (indef) tally(); indef = 1; defs++; hw = 0; hb = 0 }
/^judgement /       { if (indef) tally(); indef = 0 }
indef && /where/    { hw = 1 }
indef && /builtin/  { hb = 1; bmark++ }
/^  mode /          { modes++ }
/^  premise /       { prem++; c = $0; sub(/\(\*.*/, "", c); if (c ~ / fresh [a-z]+[ \t]*$/) fresh++ }
/^  equality /      { eq++ }
/^convention /      { conv++ }
/^reading /         { rd++ }
/^judgement /       { jud++ }
/^derived /         { der++ }
function tally() { if (hw) wdefs++; if (hb) bdefs++ }
END {
  sites = modes + prem + eq + conv + rd
  p("lines", NR, "wc -l")
  p("ruletext", rl, "lines of the `rule` blocks: premises and conclusions, without the dashes, the header and the `comment`")
  p("rules", rules, "`rule` headers")
  p("perrule", sprintf("%.1f", rl / rules), "rule text / rules")
  p("sites", sites, "lines of the `execution` and `reading` sections: mode + premise + equality + convention + reading")
  p("mode lines", modes, "`mode` lines")
  p("premise lines", prem, "`premise` lines (kinds of non-judgement premise)")
  p("fresh premises", fresh, "`premise ... fresh x` lines")
  p("equality lines", eq, "`equality` lines")
  p("convention lines", conv, "`convention` lines")
  p("readings", rd, "`reading` headers")
  p("judgements", jud, "`judgement` lines")
  p("derived forms", der, "`derived` lines")
  p("builtins", bmark, "`builtin` markers in the `define` section")
  p("defines", defs, "`define` headers")
  p("defines by where", wdefs, "defines with a `where` clause")
  p("defines builtin", bdefs, "defines carrying a `builtin` marker (one carries both)")
}
function p(k, v, h) { printf "%s\t%s\t%s\n", k, v, h }
' N-H1.rs
}

# ---------------------------------------------------------------------
# N-H2.md: the specimen text is the SML in the ```sml block (measure-H2.md
# §1): code lines that are neither blank nor comment-only, split into the
# scaffolding (the two regions headed "Scaffolding" and "Dynamic
# semantics: s threaded") and the rules.  A rule is a `rule n "name"`
# header in the block.  The annotations are the execution section of
# N-H1.rs (the translation's only input besides the rule text); the
# builtins are Ott's 53 Parameters plus the scaffolding definitions.
# ---------------------------------------------------------------------
measure_h2() {
awk -v ottpar="$1" -v h1sites="$2" '
/^```sml/ { inblk = 1; scaf = 1; next }
/^```/    { inblk = 0 }
inblk {
  if ($0 ~ /rule [0-9]+ +"/) rules += gsub(/rule [0-9]+ +"/, "&")
  if ($0 ~ /^\(\* rules? [0-9]/) scaf = 0
  if ($0 ~ /Scaffolding the translation/ || $0 ~ /Dynamic semantics: s threaded/) scaf = 1
  if ($0 ~ /^[ \t]*$/) next
  if ($0 ~ /^[ \t]*\(\*/ && $0 ~ /\*\)[ \t]*$/) next
  if (scaf) { sl++; if ($0 ~ /^(fun|val|type|datatype|exception) /) sdef++ } else rl++
}
END {
  p("lines", NR, "wc -l")
  p("ruletext", rl, "code lines of the generated SML for the nine rules (the ```sml block, blank and comment-only lines excluded, scaffolding excluded)")
  p("rules", rules, "`rule n \"name\"` headers in the block")
  p("perrule", sprintf("%.1f", rl / rules), "rule text / rules")
  p("scaffolding lines", sl, "code lines of the two scaffolding regions of the block")
  p("sites", h1sites, "the execution section of N-H1.rs (its mode, premise, equality, convention and reading lines), the translation'\''s only input; what the translator decides unwritten: measure-H2.md §2")
  p("builtins", ottpar + sdef, "the Coq Parameters of N-P1-ott.ott (" ottpar ") + the scaffolding definitions of the block (" sdef ": fun/val/type/datatype/exception); measure-H2.md §3 counts 53 + 7")
  p("scaffolding definitions", sdef, "fun/val/type/datatype/exception lines in the scaffolding regions")
}
function p(k, v, h) { printf "%s\t%s\t%s\n", k, v, h }
' N-H2.md
}

# ---------------------------------------------------------------------
# N-P1-ott.ott: rule text = the lines of the `defns` blocks that are
# premises or conclusions (not `defn` headers, not the `---- :: name`
# lines, not comments, not blank).  Rules = the `---- :: name` lines.
# Homs, Parameters, productions are counted where they occur.
# ---------------------------------------------------------------------
measure_p1() {
awk '
/^defns/   { indefns = 1; next }
/^(funs|embed|grammar|terminals|subrules|parsing|substitutions|freevars|metavar|indexvar)/ { indefns = 0 }
/^grammar/ { ingram = 1 }
/^terminals ::/ { ingram = 0; interm = 1 }
/^formula ::/   { inform = 1 }
interm && /^[ \t]*$/ { interm = 0 }
inform && /^[ \t]*$/ { inform = 0 }
interm && /^  \| /   { term++ }
inform && /^  \| /   { fprod++ }
ingram && !interm && /::=/ && !/^[ \t|%]/ { nonterm++ }
/^Parameter / { par++ }
/^subrules/ { subr++ }
/^parsing/  { pars++ }
/^fun$/ || /^fun / { if (infuns) funs++ }
/^funs/     { infuns = 1 }
/^defns/    { infuns = 0 }
{ coq += gsub(/\{\{ coq/, "&"); tex += gsub(/\{\{ tex/, "&"); com += gsub(/\{\{ com/, "&")
  meta += gsub(/:: M ::/, "&"); sugar += gsub(/:: S ::/, "&") }
indefns {
  if ($0 ~ /^defn$/ || $0 ~ /^defn /) { if (hadrules == 0 && seen) zero++; seen = 1; hadrules = 0; next }
  if ($0 ~ /^[ \t]*$/ || $0 ~ /^%/ || $0 ~ /:: '\'''\'' ::=/ || $0 ~ / by[ \t]*$/) next
  if ($0 ~ /^-+ *::/) { rules++; hadrules++; next }
  dis += gsub(/:[SD][A-Za-z]*:/, "&")
  rl++
}
END {
  if (hadrules == 0 && seen) zero++
  p("lines", NR, "wc -l")
  p("ruletext", rl, "premise and conclusion lines of the `defns` blocks (no `defn` headers, dashes, comments)")
  p("rules", rules, "`---- :: name` lines (Ott rules; 88 book rules become more through the options and the convention copies)")
  p("perrule", sprintf("%.1f", rl / rules), "rule text / Ott rules")
  p("sites", NR - rl, "lines beyond the rule text (lines - rule text): the homs, productions, Parameters below")
  p("coq homs", coq, "`{{ coq` occurrences")
  p("tex homs", tex, "`{{ tex` occurrences")
  p("com homs", com, "`{{ com` occurrences")
  p("formula productions", fprod, "productions of the `formula` block")
  p("meta productions", meta, "`:: M ::` productions")
  p("sugar productions", sugar, "`:: S ::` productions")
  p("disambiguations", dis, "`:Satexp:`-style premise tags inside the defns")
  p("terminals", term, "productions of the `terminals` block")
  p("nonterminals", nonterm, "nonterminal headers of the `grammar` section (formula included)")
  p("zero-rule defns", zero, "`defn` blocks with no rule")
  p("parsing", pars, "`parsing` blocks")
  p("subrules", subr, "`subrules` blocks")
  p("funs", funs, "`fun` clauses of the `funs` block (derived forms)")
  p("builtins", par, "Coq `Parameter`s of the embed block")
}
function p(k, v, h) { printf "%s\t%s\t%s\n", k, v, h }
' N-P1-ott.ott
}

# ---------------------------------------------------------------------
# N-P2-twelf.elf: a rule block starts at a `% (n)` marker (`% [+] (n)`
# for a rule outside N that N'\''s grammar forces) in sections 4, 7 and 8
# and runs to the next marker or section header; its rule text is the
# non-blank lines that are not `%` lines (clauses, their continuations and
# the declarations of their helper relations, as measure-P2.md §1.1
# counts).  Relation families = declarations `name : ... -> type.`; the
# judgement families are the book'\''s judgement forms (el-/ev-/pm- plus the
# derived-form hooks), the rest is auxiliary.
# ---------------------------------------------------------------------
measure_twelf() {
awk '
/^%%% ---- / { sec = $3 + 0; cur = 0 }
(sec == 4 || sec == 7 || sec == 8) && /^% \(/        { blk++; cur = 1; plus = 0; next }
(sec == 4 || sec == 7 || sec == 8) && /^% \[\+\] \(/ { blk++; cur = 1; plus = 1; pblk++; next }
cur && !/^[ \t]*$/ && !/^%/ { if (plus) pl++; else rl++ }
/^x[0-9]+-[0-9]+ :/ { xcl++ }
/^%abbrev/ { abbrev++ }
{ modes += gsub(/%mode/, "&"); pi += gsub(/\{[a-z]+:[a-z]+\}/, "&"); neq += gsub(/<- nat-neq/, "&") }
{ s = $0
  while (match(s, /[a-zA-Z][a-zA-Z0-9\/'\''-]* : [^.]* -> type\./)) {
    name = substr(s, RSTART, RLENGTH); sub(/ :.*/, "", name); rel++
    if (name ~ /^(el|ev|pm)-(atexp|exprow|exp|match|mrule|dec|valbind|datbind|conbind|exbind|atpat|patrow|pat|ty|tys|tyopt|strexp|strdec|sigexp|spec|funbind)$/ || name ~ /^derived-/) jud++
    s = substr(s, RSTART + RLENGTH) }
  typ += gsub(/[a-zA-Z][a-zA-Z0-9\/'\''-]* : type\./, "&") }
END {
  p("lines", NR, "wc -l")
  p("ruletext", rl, "clause lines of the rule blocks of N (sections 4, 7, 8; `% (n)` markers)")
  p("rules", blk - pblk, "`% (n)` rule blocks of N")
  p("perrule", sprintf("%.1f", rl / (blk - pblk)), "rule text / rule blocks")
  p("rules outside N", pblk, "`% [+] (n)` blocks")
  p("lines outside N", pl, "clause lines of the `[+]` blocks")
  p("sites", modes + xcl + pi, "%mode + exception-convention clauses + Pi-bound parameters")
  p("%mode", modes, "`%mode` declarations")
  p("exception clauses", xcl, "clauses `x<n>-<k>` (the exception convention written out)")
  p("Pi-bound", pi, "`{x:type}` binders in clauses")
  p("%abbrev", abbrev, "`%abbrev` lines")
  p("nat-neq premises", neq, "`<- nat-neq` premises (apartness in place of negation)")
  p("relation families", rel, "declarations `name : ... -> type.`")
  p("type families", typ, "declarations `name : type.`")
  p("judgement families", jud, "relation families named after the book'\''s judgement forms (el-, ev-, pm-) and the derived-form hooks")
  p("builtins", rel - jud, "auxiliary relation families (relation families - judgement families); Twelf has no builtins")
}
function p(k, v, h) { printf "%s\t%s\t%s\n", k, v, h }
' N-P2-twelf.elf
}

# ---------------------------------------------------------------------
# N-P2-makam.makam and N-P2-aprolog.apl: a rule block starts at a
# `(* (n) ...` marker (`(* [+] (n)` outside N) in sections 4, 7 and 8 and
# runs to the next marker; its rule text is the non-blank, non-comment
# lines (clauses, continuations, declarations of the helpers written for
# the rule).  Comments are `(* ... *)`, possibly over several lines.
# Predicates: Makam `name : ... prop.`; alpha-Prolog `pred name(...)`.
# ---------------------------------------------------------------------
measure_lp() {
# $1 = file, $2 = dialect (makam | aprolog)
awk -v dialect="$2" '
{ if (incom) { if (index($0, "*)")) incom = 0; next } }
/^\(\* ---- / { match($0, /[0-9]+\./); sec = substr($0, RSTART, RLENGTH - 1) + 0; cur = 0 }
/^[ \t]*\(\*/ {
  if (sec == 4 || sec == 7 || sec == 8) {
    if ($0 ~ /^\(\* \(/) { blk++; cur = 1; plus = 0 }
    else if ($0 ~ /^\(\* \[\+\] \(/) { blk++; cur = 1; plus = 1; pblk++ } }
  if (!index($0, "*)")) incom = 1
  next }
{ code = $0; sub(/\(\*.*/, "", code) }
cur && code !~ /^[ \t]*$/ { if (plus) pl++; else rl++ }
code !~ /^[ \t]*$/ {
  nots += gsub(/not\(/, "&", code); ifs += gsub(/ if /, "&", code)
  refl += gsub(/refl\.[a-z]+/, "&", code); props += gsub(/\{prop\|/, "&", code)
  hash += gsub(/ # /, "&", code); cuts += gsub(/!/, "&", code)
  if (code !~ /^then_/) thens += gsub(/then_ /, "&", code)
  if (dialect == "makam") {
    s = code
    while (match(s, /[a-z_][a-zA-Z0-9_'\'']* : [^.]*prop\./)) {
      name = substr(s, RSTART, RLENGTH); sub(/ :.*/, "", name); pred++
      if (name ~ /^(el|ev|pm)_(atexp|exprow|exp|match|mrule|dec|valbind|datbind|conbind|exbind|atpat|patrow|pat|ty|tys|tyopt|strexp|strdec|sigexp|spec|funbind)$/ || name ~ /^derived_/) jud++
      s = substr(s, RSTART + RLENGTH) } }
  else if (code ~ /^pred /) {
    name = code; sub(/^pred /, "", name); sub(/\(.*/, "", name); pred++
    if (name ~ /^(el|ev|pm)_(atexp|exprow|exp|match|mrule|dec|valbind|datbind|conbind|exbind|atpat|patrow|pat|ty|tys|tyopt|strexp|strdec|sigexp|spec|funbind)$/ || name ~ /^derived_/) jud++ }
}
match($0, /\(\* [0-9]+\.[0-9]+/) { c = substr($0, RSTART); xcl += gsub(/[0-9]+\.[0-9]+/, "&", c) }
END {
  p("lines", NR, "wc -l")
  p("ruletext", rl, "clause lines of the rule blocks of N (sections 4, 7, 8; `(* (n)` markers; comments excluded)")
  p("rules", blk - pblk, "`(* (n)` rule blocks of N (a block may serve two rules, e.g. 133/134)")
  p("perrule", sprintf("%.1f", rl / (blk - pblk)), "rule text / rule blocks")
  p("rules outside N", pblk, "`(* [+] (n)` blocks")
  p("lines outside N", pl, "clause lines of the `[+]` blocks")
  if (dialect == "makam") {
    p("sites", nots + ifs + refl + thens, "not(...) + if/then/else + refl.* reflection + then_ uses")
    p("not", nots, "`not(` on code lines")
    p("if", ifs, "` if ` on code lines")
    p("refl", refl, "`refl.*` reflection predicates (the modes written as tests)")
    p("then_ uses", thens, "`then_ ` on code lines other than its own declaration and clauses (the exception convention as a combinator)")
    p("prop blocks", props, "`{prop|` lambda bodies")
    p("predicates", pred, "declarations `name : ... prop.`")
  } else {
    p("sites", nots + hash + cuts + xcl, "not(...) + freshness tests # + cuts + exception-convention clauses")
    p("not", nots, "`not(` on code lines")
    p("freshness tests", hash, "` # ` on code lines")
    p("cuts", cuts, "`!` on code lines")
    p("exception clauses", xcl, "rule-premise pairs n.k in the `(* n.k *)` markers (the exception convention written out; a shared clause is marked for each rule it serves)")
    p("predicates", pred, "`pred` declarations")
  }
  p("judgement predicates", jud, "predicates named after the book'\''s judgement forms (el_, ev_, pm_) and the derived-form hooks")
  p("builtins", pred - jud, "auxiliary predicates (predicates - judgement predicates); the standard library is listed in measure-P2.md")
}
function p(k, v, h) { printf "%s\t%s\t%s\n", k, v, h }
' "$1"
}

# ---------------------------------------------------------------------
# N-P3-k.k: a rule block starts at a `// [n]` marker (`// [n:I]` is a
# sort injection, a rule with no text) and runs to the next marker, the
# next `// ----` heading or the module end; its rule text is the `rule`
# and `context` lines and their continuation lines (starting with `<` or
# `requires`), except lines marked `[eng]` (measure-P3.md).
# ---------------------------------------------------------------------
measure_k() {
awk '
/\/\/ ----/ || /^(module|endmodule)/ || /\/\/ \[A\]/ { cur = 0 }
/\/\/ \[[0-9]+:I\]/ { rules++; cur = 0; next }
/\/\/ \[[0-9]+\]/   { rules++; cur = 1; next }
cur && !/\[eng\]/ && (/^[ \t]*(rule|context)[ \t]/ || /^[ \t]*(<|requires)/) { rl++ }
/\[eng\]/   { eng++ }
/\[builtin\]/ { bi++ }
/\/\/\?/    { unc++ }
/=T=/ || /=Ts=/ { unif++ }
/^[ \t]*context / { ctx++ }
/\[owise\]/ { owise++ }
/<mgu> \.Map <\/mgu>/ || /<nextUv> 0 <\/nextUv>/ { cells++ }
/^[ \t]*<[a-zA-Z]+> .* <\/[a-zA-Z]+>[ \t]*(\/\/.*)?$/ && inconf { allcells++ }
/^[ \t]*configuration/ { inconf = 1 }
/^[ \t]*<\/(static|dynamic)>/ { inconf = 0 }
{ strict += gsub(/[[,] *(seq)?strict/, "&"); macro += gsub(/\[macro/, "&")
  nuv += gsub(/<nextUv> N => N \+Int/, "&"); bang += gsub(/!N:Int/, "&")
  rest += gsub(/restore(C|Env|B)\(/, "&") }
END {
  p("lines", NR, "wc -l")
  p("ruletext", rl, "`rule`/`context` lines and their continuations after a `// [n]` marker, lines marked `[eng]` excluded")
  p("rules", rules, "`// [n]` markers, the two `[n:I]` sort injections included")
  p("perrule", sprintf("%.1f", rl / rules), "rule text / rules")
  p("sites", eng + unif + unc + strict + ctx + macro, "[eng] lines + unification lines + uncertain-syntax lines + strictness attributes + context declarations + macro attributes")
  p("[eng] lines", eng, "lines marked `[eng]` (frames, restores, heating, the packet rule)")
  p("unification lines", unif, "lines with `=T=` or `=Ts=`")
  p("uncertain syntax", unc, "lines marked `//?`")
  p("strictness attributes", strict, "`strict`/`seqstrict` attributes on productions")
  p("context declarations", ctx, "`context` lines")
  p("macro attributes", macro, "`[macro]` attributes")
  p("engine cells", cells, "`<mgu>` and `<nextUv>` in the configuration")
  p("configuration cells", allcells, "cells of the two configurations")
  p("nextUv increments", nuv, "`<nextUv> N => N +Int` occurrences")
  p("fresh !N", bang, "`!N:Int` occurrences")
  p("restores", rest, "`restoreC(`/`restoreEnv(`/`restoreB(` occurrences")
  p("owise", owise, "`[owise]` attributes")
  p("builtins", bi, "lines marked `[builtin]` (declarations without a body)")
}
function p(k, v, h) { printf "%s\t%s\t%s\n", k, v, h }
' N-P3-k.k
}

# ---------------------------------------------------------------------
# N-P3-redex.rkt: a clause of a define-judgment-form runs from its `[` to
# the line ending in `]`; its name is the string after the dashes.  A
# name "n", "n'\''" or "n-f" belongs to rule n; a name containing "-p" is
# an exception-convention clause; a non-numeric name (u-*) is engine text.
# Rule text = every line of the clauses of the rules of N, the bar
# included (measure-P3.md §1).
# ---------------------------------------------------------------------
measure_redex() {
awk -v nlist="$NLIST" '
BEGIN { n = split(nlist, a, " "); for (i = 1; i <= n; i++) inN[a[i]] = 1 }
/; \?/ { unc++ }
/^\(define-judgment-form/ { inform = 1; next }
/^\(define-metafunction/  { inmf = 1; mf++; mfl++; if (endsform($0)) inmf = 0; next }
inmf { mfl++; if (endsform($0)) inmf = 0; next }
inform {
  if ($0 ~ /^[ \t]*#:mode/) modes++
  if ($0 ~ /^[ \t]*#:contract/) contracts++
  if ($0 ~ /^  \[/) { inclause = 1; cl = 0; name = ""; w = 0; sc = 0; uq = 0; sv = 0 }
  if (inclause) {
    cl++
    if ($0 ~ /---- *"/) { t = $0; sub(/.*---- *"/, "", t); sub(/".*/, "", t); name = t }
    w += gsub(/\(where /, "&"); sc += gsub(/\(side-condition/, "&"); uq += gsub(/,\(|,@/, "&")
    m = split($0, toks, /[^A-Za-z0-9_'\'']+/)
    for (i = 1; i <= m; i++) if (toks[i] ~ /^s_[0-9]+$/) sv++
    if (endsclause($0)) {
      inclause = 0
      r = -1; if (name ~ /^[0-9]/) { match(name, /^[0-9]+/); r = substr(name, 1, RLENGTH) + 0 }
      if (r >= 0 && !inN[r]) { ol += cl; ocl++; svo += sv }
      else if (name ~ /-p/) { pcl++; pl += cl; svp += sv }
      else if (r >= 0) { rl += cl; ncl++; seen[r]++; wn += w; scn += sc; uqn += uq; svn += sv }
      else { el += cl; ecl++ }
      if (endsform($0)) inform = 0 } }
}
function strip(s) { sub(/;.*/, "", s); sub(/[ \t]*$/, "", s); return s }
function endsclause(s) { s = strip(s); return s ~ /\]\)?$/ }
function endsform(s)   { s = strip(s); return s ~ /\]\)$/ }
END {
  for (r in seen) { rules++; if (seen[r] > 1) multi++ }
  p("lines", NR, "wc -l")
  p("ruletext", rl, "lines of the judgment-form clauses named after a rule of N (the bar included)")
  p("rules", rules, "rules of N with at least one clause")
  p("clauses of N", ncl, "clauses named n, n'\'', n-f")
  p("rules with several clauses", multi, "rules of N written as two or more clauses (the options and the FAIL splits)")
  p("perrule", sprintf("%.1f", rl / rules), "rule text / rules")
  p("exception clauses", pcl, "clauses named *-p* (the exception convention written out)")
  p("exception clause lines", pl, "lines of those clauses")
  p("clauses outside N", ocl, "clauses of rules outside N (92, 95, 157, ...) in " ol " lines")
  p("engine clauses", ecl, "clauses of unify/uh in " el " lines")
  p("sites", modes + contracts + wn + scn + uqn + svn + svp + svo + pcl + unc, "#:mode + #:contract + where + side-condition + unquoted escapes + state variables + exception clauses + uncertain-syntax lines")
  p("#:mode", modes, "`#:mode` declarations")
  p("#:contract", contracts, "`#:contract` declarations")
  p("where premises", wn, "`(where` in the clauses of N")
  p("side-condition premises", scn, "`(side-condition` in the clauses of N")
  p("unquoted escapes", uqn, "`,(` and `,@` in the clauses of N")
  p("state variables", svn + svp + svo, "`s_i` occurrences in the judgment-form clauses (" svn " in the clauses of N, " svp " in the exception clauses, " svo " outside N)")
  p("uncertain syntax", unc, "lines marked `; ?`")
  p("metafunction lines", mfl, "lines of the define-metafunction forms")
  p("builtins", mf, "`define-metafunction` forms (nothing is built in; the stubs are named in measure-P3.md §3)")
}
function p(k, v, h) { printf "%s\t%s\t%s\n", k, v, h }
' N-P3-redex.rkt
}

# ---------------------------------------------------------------------
# N-P4-hamlet.sml: rule text = the code lines (not blank, not comment-only)
# of the rule-bearing functions (`fun`/`and elab*`, `eval*`) of the four
# rule structures, from a `(* [Rule n] *)` marker to the next, the clause
# head before the marker included; markers saying "outside N" are left
# out.  Helpers = the fun/and definitions outside those functions.
# ---------------------------------------------------------------------
measure_p4() {
awk -v nlist="$NLIST" '
BEGIN { n = split(nlist, a, " "); for (i = 1; i <= n; i++) inN[a[i]] = 1 }
{ if (incom) { if (index($0, "*)")) incom = 0; next } }
/^structure (ElabCore|ElabModule|EvalCore|EvalModule) =/ { instr = 1; rfun = 0; cur = 0 }
/^end/ { if (instr) { instr = 0; rfun = 0; cur = 0 } }
/^[ \t]*\(\* \[Rules? [0-9]/ {
  if (!index($0, "*)")) incom = 1
  if (instr && rfun) {
    match($0, /[0-9]+/); r = substr($0, RSTART, RLENGTH) + 0
    cur = (inN[r] && !index($0, "outside N")) ? 1 : 2
    if (cur == 1) seen[r] = 1
    if (pend) { if (cur == 1) rl++; else ol++; pend = 0 } }
  next }
/^[ \t]*\(\*/ { if (!index($0, "*)")) incom = 1; next }
/^[ \t]*$/ { next }
{ code++
  if (pend) { if (cur == 1) rl++; else if (cur == 2) ol++; else hl++; pend = 0 }
  if ($0 ~ /^[ \t]*(fun|and) /) {
    name = $0; sub(/^[ \t]*(fun|and) /, "", name); sub(/[ (].*/, "", name)
    if (instr && name ~ /^(elab|eval)/) { rfun = 1; rfuns++; if ($0 ~ /^[ \t]*(fun|and) eval[A-Za-z]+ s / ) sfuns++; pend = 1; next }
    rfun = 0; cur = 0; helpers++ }
  if (!rfun) { hl++; next }
  unify += gsub(/unifyOr/, "&"); inst += gsub(/instance /, "&"); guess += gsub(/guess /, "&")
  opt += gsub(/_opt of/, "&"); chk += gsub(/check \(/, "&"); err += gsub(/raise Error/, "&"); groups += gsub(/val which = ref/, "&")
  trace += gsub(/R "[0-9]+"|Trace\.rule \(fn \(\) => !which\)/, "&")
  pack += gsub(/Trace\.raiseAs|raise Pack|handle Pack/, "&"); mres += gsub(/mapRES/, "&")
  m = split($0, toks, /[^A-Za-z0-9_'\'']+/)
  for (i = 1; i <= m; i++) if (toks[i] ~ /^s[0-9]+$/ || toks[i] ~ /^s'\''+$/) states++
  if (cur == 1) rl++
  else if (cur == 2) ol++
  else hl++ }
END {
  for (r in seen) rules++
  p("lines", NR, "wc -l")
  p("code lines", code, "lines that are neither blank nor comment-only")
  p("ruletext", rl, "code lines of the rule-bearing functions between the `(* [Rule n] *)` markers of N, the clause head included")
  p("rules", rules, "rules of N with a `(* [Rule n] *)` marker in a rule-bearing function")
  p("perrule", sprintf("%.1f", rl / rules), "rule text / rules")
  p("lines outside N", ol, "code lines under markers saying \"outside N\"")
  p("sites", rfuns + sfuns + states + unify + inst + guess + opt + chk + groups + trace, "rule-bearing functions + state parameters + named states + unifications + instantiations + guesses + option splits + checks + dispatch groups + trace wrappers")
  p("rule-bearing functions", rfuns, "`fun`/`and elab*`, `eval*` in the four rule structures (parameter order fixed once each)")
  p("state parameters", sfuns, "rule-bearing functions whose first parameter is `s`")
  p("named states", states, "occurrences of s1, s2, s'\'', s'\'''\'' ... in the rule-bearing functions (N and the scaffolding rules outside N)")
  p("unifications", unify, "`unifyOr` calls in the rule-bearing functions")
  p("instantiations", inst, "`instance` calls in the rule-bearing functions")
  p("guesses", guess, "`guess` calls in the rule-bearing functions")
  p("option splits", opt, "`case x_opt of` in the rule-bearing functions")
  p("checks", chk, "`check (` calls in the rule-bearing functions")
  p("dispatch groups", groups, "`val which = ref` dispatch clauses (one clause, several rules)")
  p("trace wrappers", trace, "`R \"n\"` and `Trace.rule (fn () => !which)` wrappers in the rule-bearing functions")
  p("packet sites", pack, "`raise Pack`, `Trace.raiseAs`, `handle Pack` in the rule-bearing functions")
  p("mapRES", mres, "`mapRES` in the rule-bearing functions")
  p("raise Error", err, "`raise Error` in the rule-bearing functions (messages the book does not have)")
  p("builtins", helpers, "fun/and definitions outside the rule-bearing functions, in " hl " code lines")
  p("helper lines", hl, "code lines outside the rule-bearing functions")
}
function p(k, v, h) { printf "%s\t%s\t%s\n", k, v, h }
' N-P4-hamlet.sml
}

# ---------------------------------------------------------------------
# Run the counts and assemble measure.md.
# ---------------------------------------------------------------------
H1=$(measure_h1)
P1=$(measure_p1)
OTTPAR=$(printf '%s\n' "$P1" | awk -F'\t' '$1 == "builtins" { print $2 }')
H2=$(measure_h2 "$OTTPAR" "$(printf "%s\n" "$H1" | awk -F"\t" '$1 == "sites" { print $2 }')")
TW=$(measure_twelf)
MK=$(measure_lp N-P2-makam.makam makam)
AP=$(measure_lp N-P2-aprolog.apl aprolog)
KK=$(measure_k)
RX=$(measure_redex)
P4=$(measure_p4)

get() { printf '%s\n' "$2" | awk -F'\t' -v k="$1" '$1 == k { print $2; exit }'; }

row() {
  # $1 label, $2 file, $3 counts, $4..$7 the four readings
  printf '| %s | `%s` | %s | %s | %s | %s | %s | %s | %s | %s | %s | %s |\n' \
    "$1" "$2" "$(get lines "$3")" "$(get ruletext "$3")" "$(get rules "$3")" \
    "$(get perrule "$3")" "$(get sites "$3")" "$(get builtins "$3")" "$4" "$5" "$6" "$7"
}

breakdown() {
  # $1 label, $2 counts
  printf '%s\n' "$2" | awk -F'\t' -v l="$1" '{ printf "| %s | %s | %s | %s |\n", l, $1, $2, $3 }'
}

DATE=$(date -u +%Y-%m-%d)

{
cat <<'EOF'
# measure.md: the specimen suite, counted

Regenerated by `sh measure.sh` from the specimen files in this directory.
The counts are made by the awk programs of the script, one per format;
the breakdown table says, for every number, what was counted.  The last
four columns are readings, not counts: they name the section of the
`measure-*.md` file (or of the roadmap) that answers the question.

"Rule text" is the lines of the specimen that belong to the rules of N
(premises and conclusions; clauses; `rule` lines; function clauses), per
the format; "rules" is the number of rule headers, blocks or markers the
format has for the 88 rules of N (Ott and the logic-programming dialects
carry more or fewer blocks than 88 because of the options, the conventions
and the shared dispatch clauses).  "Annotation sites" is the sum of the
counts the breakdown lists for that specimen under that heading;
"builtins / auxiliaries" is the number of operations the specimen defers
to its engine, or must write out as helpers when the engine has none.

| specimen | file | lines | rule text | rules | lines per rule | annotation sites | builtins / auxiliaries | fresh names, state, conventions | rules 15 and 54 typeset | ran | headroom |
|---|---|---:|---:|---:|---:|---:|---:|---|---|---|---|
EOF
row "H1 runespec" N-H1.rs "$H1" \
  "$(get 'fresh premises' "$H1") \`fresh\` premises and $(get 'convention lines' "$H1") \`convention\` lines in N-H1.rs; readings in its \`reading\` section" \
  "see docs/plans/specification.md, The document" \
  "see docs/plans/specification.md, The calibration prototype" \
  "see H-rules-H1.md"
row "H2 translation" N-H2.md "$H2" "see measure-H2.md §4" "see measure-H2.md §5" "see measure-H2.md §6" "see measure-H2.md §7"
row "P1 Ott" N-P1-ott.ott "$P1" "see measure-P1.md §4" "see measure-P1.md §5" "see measure-P1.md §6" "see measure-P1.md §7"
row "P2 Twelf" N-P2-twelf.elf "$TW" "see measure-P2.md §1.4" "see measure-P2.md §1.5" "see measure-P2.md §1.6" "see measure-P2.md §1.7"
row "P2 Makam" N-P2-makam.makam "$MK" "see measure-P2.md §2.4" "see measure-P2.md §2.5" "see measure-P2.md §2.6" "see measure-P2.md §2.7"
row "P2 alpha-Prolog" N-P2-aprolog.apl "$AP" "see measure-P2.md §3.4" "see measure-P2.md §3.5" "see measure-P2.md §3.6" "see measure-P2.md §3.7"
row "P3 K" N-P3-k.k "$KK" "see measure-P3.md §4" "see measure-P3.md §5" "see measure-P3.md §6" "see measure-P3.md §7"
row "P3 Redex" N-P3-redex.rkt "$RX" "see measure-P3.md §4" "see measure-P3.md §5" "see measure-P3.md §6" "see measure-P3.md §7"
row "P4 shallow SML" N-P4-hamlet.sml "$P4" "see measure-P4.md §4" "see measure-P4.md §5" "see measure-P4.md §6" "see measure-P4.md §7"
cat <<'EOF'

The book's own text of the 88 rules is the rule text of N-H1.rs.

## Breakdown

| specimen | count | value | counted as |
|---|---|---:|---|
EOF
breakdown "H1 runespec" "$H1"
breakdown "H2 translation" "$H2"
breakdown "P1 Ott" "$P1"
breakdown "P2 Twelf" "$TW"
breakdown "P2 Makam" "$MK"
breakdown "P2 alpha-Prolog" "$AP"
breakdown "P3 K" "$KK"
breakdown "P3 Redex" "$RX"
breakdown "P4 shallow SML" "$P4"
printf '\nMade by `sh measure.sh` (spec/specimens/measure.sh) on %s.\n' "$DATE"
} > "$OUT"

printf 'wrote %s\n' "$OUT"
