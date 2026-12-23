# Regular expressions

<!-- Area: XML and Web -->

Unicode regular expressions implementing W3C XML Schema (XSD) 1.1 Appendix G,
XPath/XQuery Functions and Operators 3.1 section 7.6, RFC 9485 I-Regexp, and
a portable `PcreLite` dialect.

Backreference-free, lookaround-free, atomic-free, and possessive-free patterns
execute on a linear-time Thompson/Pike NFA immune to catastrophic backtracking
(ReDoS), while patterns using backreferences, lookarounds, atomic groups, or
possessive quantifiers execute on a step-bounded memoized backtracking VM.
Unicode General Categories, CaseFolding, and Blocks use `lib/unicode`.
