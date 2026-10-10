#!/bin/sh
# spec/doc/check-names.sh -- report the symbols of the spec files that
# spec/doc/names.txt lacks.
#
#   spec/doc/check-names.sh [-v] [NAMES.txt] [FILE.rs ...]
#
# Defaults: spec/doc/names.txt and spec/sml97/{core,modules,programs}.rs,
# relative to the tree's root (the directory above spec/).  Exit status 1
# when a symbol is missing, 0 otherwise.  -v lists every symbol seen.
#
# The symbols are extracted as the loader tokenises rule text
# (src/spec/rsparse.sml lexLine), as far as awk can: comments (* *) and
# "strings" are stripped; the sections typeset from the map are scanned
# (syntax, grammar, objects, metavars, the headers of define, judgement,
# rule, convention, derived, fixity, basis, execution); the prose sections
# are not (reading and restriction bodies, the `where' bodies of define,
# which the backend sets as the object sections' text, and the right-hand
# prose of the APPLY cases).  A token is looked up as the loader's base name
# (rules.sml baseName: unions v'/p split, ^(k) and ^(1), primes and digits
# stripped), then with a trailing index letter i, k, m, n removed
# (longstridn, taui, atpatmn), then with a _subscript removed (Clos_A).
# Numbers and the keywords of the spec language itself (the stoplist
# below) are not symbols of the document.
set -u
verbose=0
if [ "${1:-}" = "-v" ]; then verbose=1; shift; fi
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
names=${1:-$root/spec/doc/names.txt}
[ $# -gt 0 ] && shift
if [ $# -eq 0 ]; then set -- "$root/spec/sml97/core.rs" "$root/spec/sml97/modules.rs" "$root/spec/sml97/programs.rs"; fi
[ -r "$names" ] || { echo "check-names: $names not found" >&2; exit 2; }

awk -v names="$names" -v verbose="$verbose" '
BEGIN {
  while ((getline l < names) > 0) {
    if (l ~ /^#/ || l ~ /^[ \t]*$/) continue
    n = split(l, f, "\t"); if (n < 2) continue
    known[f[2]] = 1
  }
  close(names)
  # keywords of the spec language (not symbols of the document)
  s = "spec syntax reserved class grammar semantics static dynamic programs objects metavars define where builtin judgement under rule comment convention except derived fixity execution mode out premise generator recursive by fresh function check lookup after unification row tail reading engine restriction warning basis overloading tyname default replaces extends packets state"
  m = split(s, a, " "); for (i = 1; i <= m; i++) stop[a[i]] = 1
  # the sections scanned; the others (reading, restriction) are prose
  s = "syntax grammar objects metavars define judgement rule convention derived fixity basis execution"
  m = split(s, a, " "); for (i = 1; i <= m; i++) scan[a[i]] = 1
  depth = 0; sect = ""
}
function strip_comments(line,   out, i, c, two) {
  out = ""
  for (i = 1; i <= length(line); i++) {
    two = substr(line, i, 2)
    if (two == "(*") { depth++; i++; continue }
    if (depth > 0 && two == "*)") { depth--; i++; continue }
    if (depth == 0) out = out substr(line, i, 1)
  }
  return out
}
function strip_strings(line) { gsub(/"[^"]*"/, " ", line); return line }
function base(t) {            # rules.sml baseName
  if (t ~ /\^\((k|1)\)$/) t = substr(t, 1, length(t) - 4)
  while (length(t) > 1 && t ~ /[0-9\x27]$/) t = substr(t, 1, length(t) - 1)
  return t
}
function found(t,   u, r) {
  if (t in known) return 1
  u = base(t); if (u in known) return 1
  for (r = 0; r < 3; r++) {
    if (u ~ /[ikmn]$/ && length(u) > 1) { u = base(substr(u, 1, length(u) - 1)); if (u in known) return 1 }
    else break
  }
  if (t ~ /_[A-Za-z]+$/) { u = t; sub(/_[A-Za-z]+$/, "", u); if (u in known) return 1 }
  if (t ~ /_\{/) { u = t; sub(/\{.*$/, "", u); if (u in known) return 1 }
  return 0
}
function see(t, where,   k, parts, j) {
  if (t == "" || t ~ /^[0-9]+$/) return
  if (t in stop) return
  if (index(t, "/") > 0 && t !~ /^\//) { k = split(t, parts, "/"); for (j = 1; j <= k; j++) see(parts[j], where); return }
  if (index(t, ".") > 0 && length(t) > 1 && t !~ /^\.+$/) { k = split(t, parts, "."); for (j = 1; j <= k; j++) see(parts[j], where); return }
  seen[t]++
  if (!found(t)) { if (!(t in missing)) missing[t] = where; miss[t]++ }
}
function lex(line, where,   i, n, c, t, j) {
  # the compound tokens the loader does not know as one (as far as awk can)
  gsub(/-fin->/, " FINARROW ", line); gsub(/\|-STAT/, " TSSTAT ", line); gsub(/\|-DYN/, " TSDYN ", line); gsub(/well-formed/, " WELLFORMED ", line)
  n = length(line); i = 1
  while (i <= n) {
    c = substr(line, i, 1)
    if (c == " " || c == "\t") { i++; continue }
    if (substr(line, i, 4) == "=/=>") { see("=/=>", where); i += 4; continue }
    t = substr(line, i, 3)
    if (t == "|->" || t == "(+)" || t == "..." || t == "==>") { see(t, where); i += 3; continue }
    t = substr(line, i, 2)
    if (t == "|-" || t == "=>" || t == "->" || t == "|>" || t == "<>" || t == ">=" || t == "<=" || t == ":=" || t == "<<" || t == ">>" || t == "::" || t == ":>") { see(t, where); i += 2; continue }
    if (c ~ /[0-9]/) { j = i; while (j <= n && substr(line, j, 1) ~ /[0-9]/) j++; i = j; continue }
    if (c ~ /[A-Za-z_#\x27]/) {
      j = i + 1
      while (j <= n && substr(line, j, 1) ~ /[A-Za-z0-9_\x27.]/) j++
      for (;;) {
        if (substr(line, j, 4) == "^(k)" || substr(line, j, 4) == "^(1)") { j += 4; continue }
        if (substr(line, j, 1) == "{" && substr(line, j - 1, 1) == "_") { while (j <= n && substr(line, j, 1) != "}") j++; j++; continue }
        if (substr(line, j, 1) == "/" && substr(line, j + 1, 1) ~ /[A-Za-z_#\x27]/) { j++; while (j <= n && substr(line, j, 1) ~ /[A-Za-z0-9_\x27.]/) j++; continue }
        break
      }
      t = substr(line, i, j - i)
      if (t ~ /\.$/ && t !~ /\.\.$/) { t = substr(t, 1, length(t) - 1); j-- }
      if (t == "FINARROW") t = "-fin->"; else if (t == "TSSTAT") t = "|-STAT"; else if (t == "TSDYN") t = "|-DYN"; else if (t == "WELLFORMED") t = "well-formed"
      see(t, where); i = j; continue
    }
    see(c, where); i++
  }
}
{
  line = strip_comments($0)
  line = strip_strings(line)
  if (line ~ /^[^ \t]/) {              # a section header
    sect = line; sub(/[ \t].*$/, "", sect)
    if (sect == "spec") next
    if (sect == "define") { if (sect in scan) lex(line, FILENAME ":" FNR); next }   # headers only; the where-bodies are prose
    if (!(sect in scan)) next
    lex(line, FILENAME ":" FNR); next
  }
  if (!(sect in scan)) next
  if (sect == "define") next
  if (sect == "rule" && line ~ /^[ \t]*-{4,}/) next          # the line of dashes
  if (sect == "basis" && line ~ /^[ \t]*APPLY\(/) sub(/\) = .*$/, ")", line)   # the cases are prose on the right
  lex(line, FILENAME ":" FNR)
}
END {
  ns = 0; for (t in seen) ns++
  nm = 0; for (t in missing) nm++
  if (verbose) { for (t in seen) printf "seen\t%s\t%d\n", t, seen[t] | "sort -k2"; close("sort -k2") }
  for (t in missing) printf "missing\t%s\t%d\t%s\n", t, miss[t], missing[t] | "sort -t\"\t\" -k3,3nr -k2"
  close("sort -t\"\t\" -k3,3nr -k2")
  printf "check-names: %d symbols in the spec files, %d missing from %s\n", ns, nm, names
  exit (nm > 0 ? 1 : 0)
}' "$@"
