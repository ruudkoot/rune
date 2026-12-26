(* Box as text, and back. What `show` writes `parse` reads as the same program;
   what a person writes is read too. The text is of S-expressions, with comments
   from `;` to the end of the line.

   ```text
   program := DECL ...
   decl    := (data NAME MASK (TYPARAM ...) [coinductive] [(view VIEW)] (NAME MASK TYPE ...) ...)
            | (alias NAME (TYPARAM ...) TYPE)
            | (abstract NAME MASK (TYPARAM ...) [(view VIEW)])
            | (define NAME MASK TYPE EXP)
            | (extern NAME MASK TYPE "SYMBOL")
            | (axiom NAME MASK TYPE)
            | (main EXP)
   mask    := :vte                       a letter for each argument: a value, a type or erased
   view    := natural | integer | positive | binary-natural | binary-integer | (truth N)
            | (fixed BITS signed) | (fixed BITS unsigned) | float | string | vector
   kind    := * | (-> KIND ... KIND)
   typaram := 'a | ('a KIND)             'a alone is of kind *
   type    := NAME | 'a | 'a.3 | any | box | (TYPE TYPE ...) | (-> TYPE ... TYPE)
            | (forall (TYPARAM ...) TYPE) | (lazy TYPE)
   exp     := x.3 | @NAME | box
            | (number TYPE 42) | (real TYPE 2.5) | (text TYPE "...")
            | (fn (PARAM ...) TYPE EXP) | (EXP ARG ...)
            | (let ((x.3 TYPE EXP) ...) EXP)
            | (con NAME (TYPE ...) EXP ...) | (field NAME INDEX EXP)
            | (match EXP TYPE (NAME (BINDER ...) EXP) ... [(else EXP)])
            | (fix ((f.3 (PARAM ...) TYPE EXP) ...) EXP) | (cofix ... EXP)
            | (array TYPE (EXP ...) [EXP]) | (delay EXP) | (force EXP)
            | (cast TYPE TYPE EXP) | (cast-at-depth TYPE TYPE EXP) | (unreachable TYPE)
   param   := BINDER | (type 'a.3) | (type 'a.3 KIND)
   binder  := (x.3 TYPE)
   arg     := EXP | (type TYPE)
   ```

   A variable is a name for people and its number. In a type, `'a.3` is the
   variable that a function binds with that number, and `'a` one that a `forall`
   or the parameters of a declaration bind. The type after the parameters of a
   function is its result's.

   A name with other characters than letters, digits, those of `_.'?!-+*/<>=&|^~$%`
   and those beyond ASCII, or that the text would take for something else, is
   written as a string: `"any"` is a type of that name, and a string where a term
   is wanted is a constant. The name of a binder that cannot stand before the point
   follows as a string: `(x.3 "a b" Nat)`. A string has the escapes `\"`, `\\`,
   `\n`, `\t`, `\r` and `\x1f;`. A real number whose digits do not give its bits
   back is written by them, in hexadecimal: `0x7ff8000000000001`.

   Area: Compiler and languages *)
signature BOX_TEXT =
sig
  (* A text that is no program: where, and what is wrong. *)
  exception Error of string

  (* `show p` is the text of `p`. *)
  val show : Box.program -> string
  (* `showDecl d` is the text of the declaration `d`. *)
  val showDecl : Box.decl -> string
  (* `showExp e` is the text of the term `e`. *)
  val showExp : Box.exp -> string
  (* `showType t` is the text of the type `t`, on one line. *)
  val showType : Box.ty -> string
  (* `showKind k` is the text of the kind `k`. *)
  val showKind : Box.kind -> string

  (* `parse text` is the program that `text` holds.

     Raises: `Error` where it is not one. Whether the program is right is not
     asked here (`BoxLint`). *)
  val parse : string -> Box.program
  (* `parseExp text` is the term that `text` holds.

     Raises: `Error` where it is not one. *)
  val parseExp : string -> Box.exp
  (* `parseType text` is the type that `text` holds.

     Raises: `Error` where it is not one.

     Example: `BoxText.parseType "(-> Nat any)" = Box.TArrow (Box.TCon "Nat", Box.TAny)` *)
  val parseType : string -> Box.ty
end
