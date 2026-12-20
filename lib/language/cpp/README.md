# Traditional C preprocessing

<!-- Area: Compiler and languages -->

The directives of a C preprocessor run over the text of another language, as `cpp -traditional` runs them: the
language reads its own lines, and the preprocessor expands macros in what it calls code and leaves its strings and
comments as they stand. Every line stays where it stood.

`Cpp.run` takes a reader of the language's lines, an include resolver and the target's width. Conditions are C's
integer expressions, evaluated by `CConst` of lib/language/c over the tokens of the directive's line alone, so that the
text around them need never be C. Macros expand as text: a body and an argument are substituted as they stand, and read
again with what follows. A directive line and a line a conditional skips become empty lines, so that a position in the
output is a position in the source; `#line` says where the following lines come from, and each line of the result
carries its place. `Cpp.confined` resolves an include only within one directory. `Cpp.cReader` reads lines of C; rhc's
reader of Haskell is `HsCpp` in lib/language/haskell.
