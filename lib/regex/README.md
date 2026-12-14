# Regular expressions

<!-- Area: XML and Web -->

Unicode regular expressions implementing W3C XML Schema (XSD) 1.1 Appendix G,
XPath/XQuery Functions and Operators 3.1 section 7.6, and RFC 9485 I-Regexp.

Backreference-free patterns execute on a linear-time Thompson/Pike NFA immune
to catastrophic backtracking (ReDoS), while XPath 3.1 patterns using numbered
backreferences `\1`..`\99` execute on a step-bounded memoized backtracking VM.
Unicode General Categories use `lib/unicode`, while `CaseFolding` (simple and
common folds) and Unicode `Blocks` tables are embedded as lazily decoded packed
tables.
