# How to read these pages

There is a page for every signature and one for every structure. **The signature says what a
member means; the structure says what it is here.** So `LIST` is where `map` is described, and
`List` is where its type is `('a -> 'b) -> 'a list -> 'b list`; `MONO_VECTOR` describes `sub`
once for the nineteen structures that implement it, and `Word8Vector` shows that its `sub` is
`vector * int -> Word8.word`. Nothing is written twice in the sources.

## A signature's page

- The table at the top says whether the specification requires the signature, how much of it is
  documented, and where its source is.
- **Synopsis**: the signature's declaration, then what its comment says about it as a whole.
- **Interface**: the text of the signature; every identifier leads to its entry.
- The entries, in the order of the source and under its section headings. An entry shows the
  specification and then its description, which for a function begins with the function applied
  to arguments, such as `take (l, i)`: those names are the names of the arguments in what follows.
  **Raises** names an exception and says when it is raised; **Law** is an equation that holds;
  **Example**, **Complexity** and **See also** are what they say. An example is more than an
  illustration: it is a claim that is true, compiled when the pages are made, with the members of
  the signature in scope, and the test suite tries it.
- A **figure** shows a rendered SVG image produced from a `Figure:` comment's `Draw.scene`
  expression, followed by a folded **Code** block (`<details><summary>Code</summary>`) holding
  the self-contained SML snippet that generated it.
- A datatype has a table of its constructors, a record one of its fields.
- A quoted block is a note on how the library reads its specification: a **Reading** of text that is
  silent, ambiguous or contradictory, an **Erratum** of the specification, a **Deviation** of the
  library from it, a choice the specification leaves to the **Implementation**, a **Limitation**.
  The identifier after the word names the note, and the check of the test suite that pins it
  when there is one.
- **Tests**, folded: the checks of the test suite whose labels name the member, by the structure
  they are written for, or by the test functor and the structures it is applied to.
- **Other implementations**, folded, when `--annotations` was given, is not from the comments of the library: what the test suite of the library finds MLton, SML/NJ, Poly/ML and MLKit to do differently, under the members whose checks show it. A remark that names a version is known of that version only; docs/basis-compat.md has the versions that were compared and the comparison as a whole.

## A structure's page

- The table at the top says which signatures the structure implements, whether the specification
  requires it, how many members it has, how many checks of the test suite name it, and where its
  source is. *none* means that no signature of the library describes it, or that the signature of
  the structure around it does.
- **Synopsis**: how the source binds the structure to its signatures.
- What the comment above the structure says, which is what is true of this structure and not of
  every one that implements the signature.
- **Members**: every member a program can name, with the type elaboration gives it here, and a
  link to where a signature describes it. A type is shown under the shortest name that reaches
  it, so that the element of `Word8Vector` is `Word8.word` and not `elem`; *a type of its own* is
  a type that only this structure makes.
- **Notes**: the notes whose id names this structure, wherever they are written. A reading of the
  specification is written in the signature's file, since it holds for every structure that
  implements it, and its id names the structure whose checks pin it.
- A member that no signature describes is not linked; the library's page of what is documented counts them.

## Anchors

Every entry has an anchor `kind-name`, where the kind is one of `val`, `type`, `exn`, `con`
(constructor), `fld` (field) and `str` (substructure), and the name is in lower case. A prime is
spelled `-prime`. A member of a substructure has the substructure before its name
(`val-kind.file`), a field what it is a field of (`fld-failed.why`). A symbolic identifier is
spelled out, after `op-`, with these names: `val-op-at` is `@`, `con-op-colon-colon` is `::`.
A library's names are ASCII; in a source that `runedoc --unicode` reads, a character above 127
is spelled `u` and its code point in hexadecimal, so that `val-u3bb` is a value named U+03BB.

| Character | Name |
| --- | --- |
| `!` | bang |
| `%` | percent |
| `&` | amp |
| `$` | dollar |
| `#` | hash |
| `+` | plus |
| `-` | minus |
| `/` | slash |
| `:` | colon |
| `<` | lt |
| `=` | eq |
| `>` | gt |
| `?` | question |
| `@` | at |
| `\` | backslash |
| `~` | tilde |
| `` ` `` | backquote |
| `^` | caret |
| `|` | bar |
| `*` | star |

---

<sub>Generated by runedoc; do not edit.</sub>
