# Box

<!-- Area: Compiler and languages -->

Box, the typed erased language between the provers and Rune's compiler: what is
left of a definition of Lean or Rocq when its proofs and its types are gone,
with the types of what computes kept. Its terms are those of MetaRocq's erased
language and its types are those of Mid; `docs/plans/language/rtt.md` has the
reasons (D15 to D17), and `docs/rtt.md` what works.

| Structure | Holds |
|---|---|
| `Box` | the language: types, terms, declarations, programs, and walks over them |
| `BoxTypes` | the declarations by name, types compared, the type of a term, casts put in |
| `BoxText` | a program as text, and back |
| `BoxLint` | the check that every node has the type its place wants, and that every cast is marked |
| `BoxEval` | what a program means: its value, or where and why it stops |
| `BoxPrims` | the externs that the evaluator knows: numbers, strings, arrays, real numbers, printing |
| `PeregrineAst` | the `.ast` files of Peregrine, untyped and typed, read and written |
| `PeregrineBox` | such a program in Box, with its types recovered, and one of Box as such |

A small program, as `BoxText` writes it:

```text
(data Nat : () (view natural) (zero :) (succ :v Nat))
(data List :t ('a) (nil :t) (cons :tvv 'a (List 'a)))
(define length :tv (forall ('a) (-> (List 'a) Nat))
  (fn ((type 'a.0)) (-> (List 'a.0) Nat)
    (fix ((length.0 ((xs.1 (List 'a.0))) Nat
            (match xs.1 Nat
              (nil () (number Nat 0))
              (cons ((x.2 'a.0) (rest.3 (List 'a.0))) (con succ () (length.0 rest.3))))))
      length.0)))
(main (@length (type Nat) (con nil (Nat))))
```

- **Every constructor and constant keeps its mask,** which says of each argument
  of the original whether a value or a type is left of it or nothing (`:tv`). An
  eraser of another file that calls it knows from that what to leave out.
- **A view says how the values of a type are held** where not as cells: numbers
  of any size, numbers of so many bits, strings, arrays. The constructors stay,
  so a match on a number means arithmetic.
- **A cast is from or to `any`,** or between two types that agree but for an
  `any` inside, and then it is marked. Nothing else is believed, and BoxLint
  refuses it.
- **A function whose arguments are all erased** is a value, computed once and at
  once. Where it must wait for its call, the eraser keeps an argument of the
  type `box`.

A program is read, checked and run with these:

```sml
val program = BoxText.parse text                 (* or PeregrineBox.read (PeregrineAst.parse text) *)
val () = BoxLint.check program
val machine =
  BoxEval.machine
    {program = program, externs = BoxPrims.externs {print = print, args = []}, steps = NONE, depth = NONE}
val () =
  case BoxEval.run machine of
    BoxEval.Value v => print (BoxEval.show v ^ "\n")
  | BoxEval.Stop {place, reason, ...} => print (place ^ ": " ^ reason ^ "\n")
```

`rtt check` names no unit of this library, and a test holds it to that
(`docs/rtt.md`, *Checking stands alone*).

Rune alone builds it.
