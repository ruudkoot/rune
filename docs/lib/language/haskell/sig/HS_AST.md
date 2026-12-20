# signature HS_AST

[Haskell front end](../README.md) &rsaquo; Compiler and languages &rsaquo; **HS_AST**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 54 of 54 entries documented |
| Tests | not listed |
| Source | [lib/language/haskell/ast\_sig.sml](../../../../../lib/language/haskell/ast_sig.sml) |

## Synopsis

```sml
signature HS_AST
structure HsAst :> HS_AST
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HsAst`](../str/HsAst.md) |  | [lib/language/haskell/ast.sml](../../../../../lib/language/haskell/ast.sml) |

The abstract syntax of Haskell 98, the Report's chapter 10, before
names and fixity are resolved (the haskell98 roadmap's D28).

It keeps what the source says: a span on every node, parentheses as
nodes, operators in flat sequences with negation as an item (fixity is
resolved after names, D29), literals and contexts as written. Every
node also has an annotation that holds its own tokens, those of the
source that are not in a node below it, each with the trivia before
it: comments, pragmas, white space, and the braces and semicolons of
layout, written or not. From the annotations [`HsPrint.exact`](../sig/HS_PRINT.md#val-exact) prints a
module as its file, byte for byte. A node that a tool makes has
[`noAnn`](#val-noann), and is printed as [`HsPrint.explicit`](../sig/HS_PRINT.md#val-explicit) prints it.

Patterns are read relaxed and checked after, so a sequence of patterns
with operators, [`PSeq`](#con-pseq), holds constructor operators only, and [`PJux`](#con-pjux)
never leaves the parser but as the patterns of a `\cases` alternative.
The forms of the extensions a module asks for (the haskell2010
roadmap's M19) are nodes of their own, which the renamer rewrites to
the Report's forms (HsRename): no stage after it sees them. Those
that carry a type for the checker (M24's `forall`, a pattern's
signature, a type argument) stay, and every stage reads them.

## Interface

<pre>
signature HS_AST =
sig
  type <a href="#type-tok">tok</a> = {<a href="#fld-tok.trivia">trivia</a> : HsToken.trivium list, <a href="#fld-tok.start">start</a> : int, <a href="#fld-tok.stop">stop</a> : int}
  type <a href="#type-ann">ann</a> = {<a href="#fld-ann.span">span</a> : HsSource.span, <a href="#fld-ann.toks">toks</a> : tok list}
  val <a href="#val-noann">noAnn</a> : ann
  type <a href="#type-qname">qname</a> = {<a href="#fld-qname.qual">qual</a> : string, <a href="#fld-qname.name">name</a> : string}
  datatype <a href="#type-name">name</a> = <a href="#con-name">Name</a> of ann * qname
  datatype <a href="#type-lit_">lit_</a> =
      <a href="#con-lint">LInt</a> of IntInf.int * string
    | <a href="#con-lfloat">LFloat</a> of string
    | <a href="#con-lchar">LChar</a> of int * string
    | <a href="#con-lstring">LString</a> of int list * string
  datatype <a href="#type-lit">lit</a> = <a href="#con-lit">Lit</a> of ann * lit_
  datatype <a href="#type-qop">qop</a> = <a href="#con-varop">VarOp</a> of name | <a href="#con-conop">ConOp</a> of name
  datatype <a href="#type-kind">kind</a> = <a href="#con-k">K</a> of ann * kind_
  and <a href="#type-kind_">kind_</a> =
      <a href="#con-kstar">KStar</a>
    | <a href="#con-kfun">KFun</a> of kind * kind
    | <a href="#con-kparen">KParen</a> of kind
    | <a href="#con-kcon">KCon</a> of name
  datatype <a href="#type-ty">ty</a> = <a href="#con-t">T</a> of ann * ty_
  and <a href="#type-ty_">ty_</a> =
      <a href="#con-tvar">TVar</a> of name
    | <a href="#con-tcon">TCon</a> of name
    | <a href="#con-tapp">TApp</a> of ty * ty
    | <a href="#con-tfun">TFun</a> of ty * ty
    | <a href="#con-tlist">TList</a> of ty
    | <a href="#con-ttuple">TTuple</a> of ty list
    | <a href="#con-tparen">TParen</a> of ty
    | <a href="#con-tsig">TSig</a> of ty * kind
    | <a href="#con-tforall">TForall</a> of name list * ty option * ty
    | <a href="#con-tseq">TSeq</a> of tyitem list
  and <a href="#type-tyitem">tyitem</a> = <a href="#con-ta">TA</a> of ty | <a href="#con-to">TO</a> of qop
  datatype <a href="#type-binder">binder</a> =
      <a href="#con-bare">Bare</a> of name
    | <a href="#con-kinded">Kinded</a> of ann * name * kind
  datatype <a href="#type-pat">pat</a> = <a href="#con-p">P</a> of ann * pat_
  and <a href="#type-pat_">pat_</a> =
      <a href="#con-pvar">PVar</a> of name
    | <a href="#con-pwild">PWild</a>
    | <a href="#con-plit">PLit</a> of lit
    | <a href="#con-pneglit">PNegLit</a> of lit
    | <a href="#con-pcon">PCon</a> of name * pat list
    | <a href="#con-prec">PRec</a> of name * (name * pat) list
    | <a href="#con-ptuple">PTuple</a> of pat list
    | <a href="#con-plist">PList</a> of pat list
    | <a href="#con-pparen">PParen</a> of pat
    | <a href="#con-pas">PAs</a> of name * pat
    | <a href="#con-plazy">PLazy</a> of pat
    | <a href="#con-pbang">PBang</a> of pat
    | <a href="#con-pnplusk">PNPlusK</a> of name * lit
    | <a href="#con-pseq">PSeq</a> of patitem list
    | <a href="#con-pjux">PJux</a> of pat list
    | <a href="#con-ppun">PPun</a>
    | <a href="#con-precwild">PRecWild</a>
    | <a href="#con-psig">PSig</a> of pat * ty
    | <a href="#con-pview">PView</a> of exp * pat
    | <a href="#con-por">POr</a> of pat list
  and <a href="#type-patitem">patitem</a> = <a href="#con-pa">PA</a> of pat | <a href="#con-po">PO</a> of qop
  and <a href="#type-exp">exp</a> = <a href="#con-e">E</a> of ann * exp_
  and <a href="#type-exp_">exp_</a> =
      <a href="#con-evar">EVar</a> of name
    | <a href="#con-econ">ECon</a> of name
    | <a href="#con-elit">ELit</a> of lit
    | <a href="#con-eapp">EApp</a> of exp * exp
    | <a href="#con-eseq">ESeq</a> of expitem list
    | <a href="#con-elam">ELam</a> of pat list * exp
    | <a href="#con-elet">ELet</a> of decl list * exp
    | <a href="#con-eif">EIf</a> of exp * exp * exp
    | <a href="#con-ecase">ECase</a> of exp * alt list
    | <a href="#con-edo">EDo</a> of stmt list
    | <a href="#con-etuple">ETuple</a> of exp list
    | <a href="#con-eparen">EParen</a> of exp
    | <a href="#con-elist">EList</a> of exp list
    | <a href="#con-eenum">EEnum</a> of exp * exp option * exp option
    | <a href="#con-ecomp">EComp</a> of exp * stmt list
    | <a href="#con-eleftsec">ELeftSec</a> of exp * qop
    | <a href="#con-erightsec">ERightSec</a> of qop * exp
    | <a href="#con-ereccon">ERecCon</a> of name * (name * exp) list
    | <a href="#con-erecupd">ERecUpd</a> of exp * (name * exp) list
    | <a href="#con-esig">ESig</a> of exp * ty option * ty
    | <a href="#con-elamcase">ELamCase</a> of alt list
    | <a href="#con-elamcases">ELamCases</a> of alt list
    | <a href="#con-etuplesec">ETupleSec</a> of exp option list
    | <a href="#con-eparcomp">EParComp</a> of exp * stmt list list
    | <a href="#con-epostfixsec">EPostfixSec</a> of exp * qop
    | <a href="#con-eprefixneg">EPrefixNeg</a> of exp
    | <a href="#con-epun">EPun</a>
    | <a href="#con-erecwild">ERecWild</a>
    | <a href="#con-etyapp">ETyApp</a> of exp * ty option
    | <a href="#con-emultiif">EMultiIf</a> of guard list
    | <a href="#con-equaldo">EQualDo</a> of string * stmt list
  and <a href="#type-expitem">expitem</a> = <a href="#con-ea">EA</a> of exp | <a href="#con-eo">EO</a> of qop | <a href="#con-eneg">ENeg</a>
  and <a href="#type-stmt">stmt</a> = <a href="#con-s">S</a> of ann * stmt_
  and <a href="#type-stmt_">stmt_</a> =
      <a href="#con-sbind">SBind</a> of pat * exp
    | <a href="#con-slet">SLet</a> of decl list
    | <a href="#con-sexp">SExp</a> of exp
  and <a href="#type-alt">alt</a> = <a href="#con-alt">Alt</a> of ann * pat * rhs
  and <a href="#type-rhs">rhs</a> = <a href="#con-rhs">Rhs</a> of ann * rhs_
  and <a href="#type-rhs_">rhs_</a> =
      <a href="#con-plain">Plain</a> of exp * decl list option
    | <a href="#con-guarded">Guarded</a> of guard list * decl list option
  and <a href="#type-guard">guard</a> = <a href="#con-guard">Guard</a> of ann * stmt list * exp
  and <a href="#type-funlhs">funlhs</a> = <a href="#con-f">F</a> of ann * funlhs_
  and <a href="#type-funlhs_">funlhs_</a> =
      <a href="#con-fprefix">FPrefix</a> of name * pat list
    | <a href="#con-finfix">FInfix</a> of pat * qop * pat
    | <a href="#con-fparen">FParen</a> of funlhs * pat list
  and <a href="#type-decl">decl</a> = <a href="#con-d">D</a> of ann * decl_
  and <a href="#type-decl_">decl_</a> =
      <a href="#con-dsig">DSig</a> of name list * ty option * ty
    | <a href="#con-ddefaultsig">DDefaultSig</a> of name list * ty option * ty
    | <a href="#con-dfixity">DFixity</a> of fixity * lit option * qop list
    | <a href="#con-dfun">DFun</a> of funlhs * rhs
    | <a href="#con-dpat">DPat</a> of pat * rhs
    | <a href="#con-dtype">DType</a> of name * binder list * ty
    | <a href="#con-dkindsig">DKindSig</a> of name list * kind
    | <a href="#con-ddata">DData</a> of ty option * name * binder list * constr list * deriv list
    | <a href="#con-dnewtype">DNewtype</a> of ty option * name * binder list * constr * deriv list
    | <a href="#con-dclass">DClass</a> of ty option * name * (binder list * fundep list) * decl list option
    | <a href="#con-dinstance">DInstance</a> of overlap option * ty option * name * ty list * decl list option
    | <a href="#con-ddefault">DDefault</a> of ty list
    | <a href="#con-dforeign">DForeign</a> of {<a href="#fld-dforeign.export">export</a> : bool, <a href="#fld-dforeign.callconv">callconv</a> : name, <a href="#fld-dforeign.safety">safety</a> : name option, <a href="#fld-dforeign.entity">entity</a> : lit option, <a href="#fld-dforeign.var">var</a> : name, <a href="#fld-dforeign.ty">ty</a> : ty}
    | <a href="#con-dderiving">DDeriving</a> of strategy option * ty option * name * ty list * ty
  and <a href="#type-fixity">fixity</a> = <a href="#con-infix">Infix</a> | <a href="#con-infixl">Infixl</a> | <a href="#con-infixr">Infixr</a>
  and <a href="#type-overlap">overlap</a> = <a href="#con-overlappable">Overlappable</a> | <a href="#con-overlapping">Overlapping</a> | <a href="#con-overlaps">Overlaps</a> | <a href="#con-incoherent">Incoherent</a>
  and <a href="#type-fundep">fundep</a> = <a href="#con-fundep">FunDep</a> of name list * name list
  and <a href="#type-constr">constr</a> = <a href="#con-c">C</a> of ann * constr_
  and <a href="#type-constr_">constr_</a> =
      <a href="#con-cplain">CPlain</a> of name * (strictness * ty) list
    | <a href="#con-cinfix">CInfix</a> of (strictness * ty) * name * (strictness * ty)
    | <a href="#con-crec">CRec</a> of name * field list
    | <a href="#con-cex">CEx</a> of name list * ty option * constr
  and <a href="#type-field">field</a> = <a href="#con-field">Field</a> of ann * name list * strictness * ty
  and <a href="#type-strictness">strictness</a> = <a href="#con-strict">Strict</a> | <a href="#con-lazy">Lazy</a> | <a href="#con-unmarked">Unmarked</a>
  and <a href="#type-strategy">strategy</a> = <a href="#con-stock">Stock</a> | <a href="#con-newtype">Newtype</a> | <a href="#con-anyclass">Anyclass</a> | <a href="#con-via">Via</a> of ty
  and <a href="#type-deriv">deriv</a> = <a href="#con-deriv">Deriv</a> of ann * strategy option * bool * (name * ty list) list
  datatype <a href="#type-entity">entity</a> = <a href="#con-ent">Ent</a> of ann * entity_
  and <a href="#type-entity_">entity_</a> =
      <a href="#con-entvar">EntVar</a> of name
    | <a href="#con-enttype">EntType</a> of name * sub option
    | <a href="#con-entmodule">EntModule</a> of name
  and <a href="#type-sub">sub</a> = <a href="#con-suball">SubAll</a> | <a href="#con-sublist">SubList</a> of name list
  datatype <a href="#type-import">import</a> = <a href="#con-import">Import</a> of ann * {qualified : bool, module : name, as_ : name option, hiding : bool,
                                     spec : entity list option}
  datatype <a href="#type-module">module</a> = <a href="#con-module">Module</a> of ann * {name : name option, exports : entity list option,
                                     imports : import list, decls : decl list}
  val <a href="#val-qname">qname</a> : string * string -&gt; qname
  val <a href="#val-nametext">nameText</a> : qname -&gt; string
  val <a href="#val-issymbolic">isSymbolic</a> : qname -&gt; bool
  val <a href="#val-isspecial">isSpecial</a> : qname -&gt; bool
  val <a href="#val-spanofexp">spanOfExp</a> : exp -&gt; HsSource.span
  val <a href="#val-spanofpat">spanOfPat</a> : pat -&gt; HsSource.span
  val <a href="#val-spanofty">spanOfTy</a> : ty -&gt; HsSource.span
  val <a href="#val-spanofdecl">spanOfDecl</a> : decl -&gt; HsSource.span
  val <a href="#val-bindername">binderName</a> : binder -&gt; name
  val <a href="#val-binderkind">binderKind</a> : binder -&gt; kind option
end
</pre>

### <a name="type-tok"></a>`tok`

```sml
type tok = {trivia : HsToken.trivium list, start : int, stop : int}
```

A token of the source as a node owns it: the bytes it covers, none
for one of layout's, and the trivia before it.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tok.trivia"></a>`trivia` | `HsToken.trivium list` |  |
| <a name="fld-tok.start"></a>`start` | `int` |  |
| <a name="fld-tok.stop"></a>`stop` | `int` |  |

### <a name="type-ann"></a>`ann`

```sml
type ann = {span : HsSource.span, toks : tok list}
```

A node's annotation: its span, and its own tokens in the order of the
source.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ann.span"></a>`span` | `HsSource.span` |  |
| <a name="fld-ann.toks"></a>`toks` | `tok list` |  |

### <a name="val-noann"></a>`noAnn`

```sml
val noAnn : ann
```

The annotation of a node that no source gave, and of every node of a
tree read with annotations off.

### <a name="type-qname"></a>`qname`

```sml
type qname = {qual : string, name : string}
```

A name as written: its qualifier, `""` for none, and the name. The
special constructors are names too: `()`, `[]`, `(,)`, `(,,)` and on,
`(->)`, and `:`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qname.qual"></a>`qual` | `string` |  |
| <a name="fld-qname.name"></a>`name` | `string` |  |

### <a name="type-name"></a>`name`

```sml
datatype name = Name of ann * qname
```

An identifier or an operator of the source, with its annotation,
whose tokens are the parentheses or backquotes around it, if any,
and the name.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-name"></a>`Name` | `ann * qname` |  |

### <a name="type-lit_"></a>`lit_`

```sml
datatype lit_ =
    LInt of IntInf.int * string
  | LFloat of string
  | LChar of int * string
  | LString of int list * string
```

A literal: its value, and its text as written.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lint"></a>`LInt` | `IntInf.int * string` | an integer |
| <a name="con-lfloat"></a>`LFloat` | `string` | a floating-point literal, whose value is a rational |
| <a name="con-lchar"></a>`LChar` | `int * string` | a character, by its code point |
| <a name="con-lstring"></a>`LString` | `int list * string` | a string, by its code points |

### <a name="type-lit"></a>`lit`

```sml
datatype lit = Lit of ann * lit_
```

A literal of the source.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lit"></a>`Lit` | `ann * lit_` |  |

### <a name="type-qop"></a>`qop`

```sml
datatype qop = VarOp of name | ConOp of name
```

An operator where an operator goes: a variable's, `+` or `` `div` ``,
or a constructor's, `:+` or `` `Cons` ``.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-varop"></a>`VarOp` | `name` |  |
| <a name="con-conop"></a>`ConOp` | `name` |  |

### <a name="type-kind"></a>`kind`

```sml
datatype kind = K of ann * kind_
```

A kind, written in a binder's signature or a type's under
KindSignatures, or a type's own under StandaloneKindSignatures.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-k"></a>`K` | `ann * kind_` |  |

### <a name="type-kind_"></a>`kind_`

```sml
datatype kind_ =
    KStar
  | KFun of kind * kind
  | KParen of kind
  | KCon of name
```

The forms of a kind: `*` under StarIsType, `k1 -> k2`, `(k)`, and a
name.

The renamer makes a name [`KStar`](#con-kstar) where it is Data.Kind's `Type` and
refuses it otherwise: no stage after it sees one.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-kstar"></a>`KStar` |  |  |
| <a name="con-kfun"></a>`KFun` | `kind * kind` |  |
| <a name="con-kparen"></a>`KParen` | `kind` |  |
| <a name="con-kcon"></a>`KCon` | `name` |  |

### <a name="type-ty"></a>`ty`

```sml
datatype ty = T of ann * ty_
```

A type, a context among them, as written.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-t"></a>`T` | `ann * ty_` |  |

### <a name="type-ty_"></a>`ty_`

```sml
datatype ty_ =
    TVar of name
  | TCon of name
  | TApp of ty * ty
  | TFun of ty * ty
  | TList of ty
  | TTuple of ty list
  | TParen of ty
  | TSig of ty * kind
  | TForall of name list * ty option * ty
  | TSeq of tyitem list
```

The forms of a type.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tvar"></a>`TVar` | `name` | a type variable |
| <a name="con-tcon"></a>`TCon` | `name` | a type constructor, `()`, `[]`, `(->)` and the tuples' among them |
| <a name="con-tapp"></a>`TApp` | `ty * ty` | an application |
| <a name="con-tfun"></a>`TFun` | `ty * ty` | `t1 -> t2` |
| <a name="con-tlist"></a>`TList` | `ty` | `[t]` |
| <a name="con-ttuple"></a>`TTuple` | `ty list` | `(t1, ..., tn)` |
| <a name="con-tparen"></a>`TParen` | `ty` | `(t)` |
| <a name="con-tsig"></a>`TSig` | `ty * kind` | `(t :: k)` under KindSignatures: `t`, of the kind `k` |
| <a name="con-tforall"></a>`TForall` | `name list * ty option * ty` |  |
| <a name="con-tseq"></a>`TSeq` | `tyitem list` | `forall a b. context => t`, heading a signature's type (ExplicitForAll); a signature that has one is `DSig (vs, NONE, T (_, TForall _))`<br><br>operands and operators before fixity (TypeOperators), which HsFixity makes applications of the operators: no stage after it sees one |

### <a name="type-tyitem"></a>`tyitem`

```sml
datatype tyitem = TA of ty | TO of qop
```

An item of a sequence of types: an operand, or an operator, a
constructor's ([`ConOp`](#con-conop): a symbol, `+` or `:+:`, or `` [`T`](#con-t) ``) or a type
variable's ([`VarOp`](#con-varop): `` `a` ``).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ta"></a>`TA` | `ty` |  |
| <a name="con-to"></a>`TO` | `qop` |  |

### <a name="type-binder"></a>`binder`

```sml
datatype binder =
    Bare of name
  | Kinded of ann * name * kind
```

A type variable a declaration's head binds: `a`, or under
KindSignatures `(a :: k)`, its parentheses and `::` the annotation's
tokens.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bare"></a>`Bare` | `name` |  |
| <a name="con-kinded"></a>`Kinded` | `ann * name * kind` |  |

### <a name="type-pat"></a>`pat`

```sml
datatype pat = P of ann * pat_
```

A pattern.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-p"></a>`P` | `ann * pat_` |  |

### <a name="type-pat_"></a>`pat_`

```sml
datatype pat_ =
    PVar of name
  | PWild
  | PLit of lit
  | PNegLit of lit
  | PCon of name * pat list
  | PRec of name * (name * pat) list
  | PTuple of pat list
  | PList of pat list
  | PParen of pat
  | PAs of name * pat
  | PLazy of pat
  | PBang of pat
  | PNPlusK of name * lit
  | PSeq of patitem list
  | PJux of pat list
  | PPun
  | PRecWild
  | PSig of pat * ty
  | PView of exp * pat
  | POr of pat list
```

The forms of a pattern.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pvar"></a>`PVar` | `name` | a variable |
| <a name="con-pwild"></a>`PWild` |  | `_` |
| <a name="con-plit"></a>`PLit` | `lit` | a literal |
| <a name="con-pneglit"></a>`PNegLit` | `lit` | `-` and a numeric literal |
| <a name="con-pcon"></a>`PCon` | `name * pat list` | a constructor and its arguments |
| <a name="con-prec"></a>`PRec` | `name * (name * pat) list` | `C {f1 = p1, ...}` |
| <a name="con-ptuple"></a>`PTuple` | `pat list` | `(p1, ..., pn)` |
| <a name="con-plist"></a>`PList` | `pat list` | `[p1, ..., pn]` |
| <a name="con-pparen"></a>`PParen` | `pat` | `(p)` |
| <a name="con-pas"></a>`PAs` | `name * pat` | `x@p` |
| <a name="con-plazy"></a>`PLazy` | `pat` | `~p` |
| <a name="con-pbang"></a>`PBang` | `pat` | `!p`, which forces its value before matching `p` (BangPatterns) |
| <a name="con-pnplusk"></a>`PNPlusK` | `name * lit` | `n+k` |
| <a name="con-pseq"></a>`PSeq` | `patitem list` | operands and constructor operators, before fixity |
| <a name="con-pjux"></a>`PJux` | `pat list` | juxtaposed patterns: the parser's, and a `\cases` alternative's |
| <a name="con-ppun"></a>`PPun` |  | a punned field's pattern, `f` of `C {f}`: the variable `f` (NamedFieldPuns) |
| <a name="con-precwild"></a>`PRecWild` |  | the last field of `C {f1 = p1, ..}`, named `..`: each field not named the variable of its name (RecordWildCards) |
| <a name="con-psig"></a>`PSig` | `pat * ty` | `p :: t`, in parentheses or before `<-` (ScopedTypeVariables) |
| <a name="con-pview"></a>`PView` | `exp * pat` | `e -> p`, in parentheses, a tuple's, a list's or a field's: e applied to the value, its result matched against p (ViewPatterns) |
| <a name="con-por"></a>`POr` | `pat list` | `(p1; ...; pn)`, its parentheses its own: the first that matches, none binding a variable (OrPatterns) |

### <a name="type-patitem"></a>`patitem`

```sml
datatype patitem = PA of pat | PO of qop
```

An item of a sequence of patterns.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pa"></a>`PA` | `pat` |  |
| <a name="con-po"></a>`PO` | `qop` |  |

### <a name="type-exp"></a>`exp`

```sml
datatype exp = E of ann * exp_
```

An expression.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-e"></a>`E` | `ann * exp_` |  |

### <a name="type-exp_"></a>`exp_`

```sml
datatype exp_ =
    EVar of name
  | ECon of name
  | ELit of lit
  | EApp of exp * exp
  | ESeq of expitem list
  | ELam of pat list * exp
  | ELet of decl list * exp
  | EIf of exp * exp * exp
  | ECase of exp * alt list
  | EDo of stmt list
  | ETuple of exp list
  | EParen of exp
  | EList of exp list
  | EEnum of exp * exp option * exp option
  | EComp of exp * stmt list
  | ELeftSec of exp * qop
  | ERightSec of qop * exp
  | ERecCon of name * (name * exp) list
  | ERecUpd of exp * (name * exp) list
  | ESig of exp * ty option * ty
  | ELamCase of alt list
  | ELamCases of alt list
  | ETupleSec of exp option list
  | EParComp of exp * stmt list list
  | EPostfixSec of exp * qop
  | EPrefixNeg of exp
  | EPun
  | ERecWild
  | ETyApp of exp * ty option
  | EMultiIf of guard list
  | EQualDo of string * stmt list
```

The forms of an expression.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-evar"></a>`EVar` | `name` | a variable, `(+)` among them |
| <a name="con-econ"></a>`ECon` | `name` | a constructor, `()` and `[]` among them |
| <a name="con-elit"></a>`ELit` | `lit` | a literal |
| <a name="con-eapp"></a>`EApp` | `exp * exp` | an application |
| <a name="con-eseq"></a>`ESeq` | `expitem list` | operands, operators and negations, before fixity |
| <a name="con-elam"></a>`ELam` | `pat list * exp` | `\p1 ... pn -> e` |
| <a name="con-elet"></a>`ELet` | `decl list * exp` | `let ds in e` |
| <a name="con-eif"></a>`EIf` | `exp * exp * exp` | `if e1 then e2 else e3` |
| <a name="con-ecase"></a>`ECase` | `exp * alt list` | `case e of alts` |
| <a name="con-edo"></a>`EDo` | `stmt list` | `do stmts` |
| <a name="con-etuple"></a>`ETuple` | `exp list` | `(e1, ..., en)` |
| <a name="con-eparen"></a>`EParen` | `exp` | `(e)` |
| <a name="con-elist"></a>`EList` | `exp list` | `[e1, ..., en]` |
| <a name="con-eenum"></a>`EEnum` | `exp * exp option * exp option` | `[e1, e2 .. e3]` and its shorter forms |
| <a name="con-ecomp"></a>`EComp` | `exp * stmt list` | `[e \| quals]` |
| <a name="con-eleftsec"></a>`ELeftSec` | `exp * qop` | `(e op)` |
| <a name="con-erightsec"></a>`ERightSec` | `qop * exp` | `(op e)` |
| <a name="con-ereccon"></a>`ERecCon` | `name * (name * exp) list` | `C {f1 = e1, ...}` |
| <a name="con-erecupd"></a>`ERecUpd` | `exp * (name * exp) list` | `e {f1 = e1, ...}` |
| <a name="con-esig"></a>`ESig` | `exp * ty option * ty` | `e :: context => t` |
| <a name="con-elamcase"></a>`ELamCase` | `alt list` | `\case alts` (LambdaCase) |
| <a name="con-elamcases"></a>`ELamCases` | `alt list` | `\cases alts`, each alternative's patterns a [`PJux`](#con-pjux) (LambdaCase) |
| <a name="con-etuplesec"></a>`ETupleSec` | `exp option list` | `(e1, , e3)`, a missing component `NONE` (TupleSections) |
| <a name="con-eparcomp"></a>`EParComp` | `exp * stmt list list` | `[e \| quals1 \| quals2 ...]` (ParallelListComp) |
| <a name="con-epostfixsec"></a>`EPostfixSec` | `exp * qop` | `(e op)` that means `op e` (PostfixOperators) |
| <a name="con-eprefixneg"></a>`EPrefixNeg` | `exp` | `-e` of an `aexp`, tighter than any operator (LexicalNegation) |
| <a name="con-epun"></a>`EPun` |  | a punned field's value, `f` of `C {f}`: the variable `f` (NamedFieldPuns) |
| <a name="con-erecwild"></a>`ERecWild` |  | the last field of `C {f1 = e1, ..}`, named `..`: each field not named the variable of its name bound there (RecordWildCards) |
| <a name="con-etyapp"></a>`ETyApp` | `exp * ty option` | `e @t`, a type argument, `NONE` for `@_` (TypeApplications) |
| <a name="con-emultiif"></a>`EMultiIf` | `guard list` | `if \| g1 -> e1 \| g2 -> e2`, each guard's arrow `->` (MultiWayIf) |
| <a name="con-equaldo"></a>`EQualDo` | `string * stmt list` | `M.do stmts`, the qualifier as written (QualifiedDo) |

### <a name="type-expitem"></a>`expitem`

```sml
datatype expitem = EA of exp | EO of qop | ENeg
```

An item of a sequence: an operand, an operator, or `-` as negation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ea"></a>`EA` | `exp` |  |
| <a name="con-eo"></a>`EO` | `qop` |  |
| <a name="con-eneg"></a>`ENeg` |  |  |

### <a name="type-stmt"></a>`stmt`

```sml
datatype stmt = S of ann * stmt_
```

A statement of `do`, or a qualifier of a comprehension.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-s"></a>`S` | `ann * stmt_` |  |

### <a name="type-stmt_"></a>`stmt_`

```sml
datatype stmt_ =
    SBind of pat * exp
  | SLet of decl list
  | SExp of exp
```

The forms of a statement.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-sbind"></a>`SBind` | `pat * exp` | `p <- e` |
| <a name="con-slet"></a>`SLet` | `decl list` | `let ds` |
| <a name="con-sexp"></a>`SExp` | `exp` | `e` |

### <a name="type-alt"></a>`alt`

```sml
datatype alt = Alt of ann * pat * rhs
```

An alternative of `case`: `p rhs`, where the right-hand side's
arrow is `->`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-alt"></a>`Alt` | `ann * pat * rhs` |  |

### <a name="type-rhs"></a>`rhs`

```sml
datatype rhs = Rhs of ann * rhs_
```

A right-hand side: an expression or guards, with a `where`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rhs"></a>`Rhs` | `ann * rhs_` |  |

### <a name="type-rhs_"></a>`rhs_`

```sml
datatype rhs_ =
    Plain of exp * decl list option
  | Guarded of guard list * decl list option
```

The forms of a right-hand side.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-plain"></a>`Plain` | `exp * decl list option` | `= e where ds` |
| <a name="con-guarded"></a>`Guarded` | `guard list * decl list option` | `\| g1 = e1 ... where ds` |

### <a name="type-guard"></a>`guard`

```sml
datatype guard = Guard of ann * stmt list * exp
```

A guard and its expression: `| g = e`, the guard its qualifiers,
Haskell 2010's pattern guards (3.13): a boolean guard, Haskell 98's
only one, is a single [`SExp`](#con-sexp).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-guard"></a>`Guard` | `ann * stmt list * exp` |  |

### <a name="type-funlhs"></a>`funlhs`

```sml
datatype funlhs = F of ann * funlhs_
```

The left-hand side of a function's equation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-f"></a>`F` | `ann * funlhs_` |  |

### <a name="type-funlhs_"></a>`funlhs_`

```sml
datatype funlhs_ =
    FPrefix of name * pat list
  | FInfix of pat * qop * pat
  | FParen of funlhs * pat list
```

The forms of a left-hand side.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fprefix"></a>`FPrefix` | `name * pat list` | `f p1 ... pn` |
| <a name="con-finfix"></a>`FInfix` | `pat * qop * pat` | `p1 op p2` |
| <a name="con-fparen"></a>`FParen` | `funlhs * pat list` | `(lhs) p1 ... pn` |

### <a name="type-decl"></a>`decl`

```sml
datatype decl = D of ann * decl_
```

A declaration.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-d"></a>`D` | `ann * decl_` |  |

### <a name="type-decl_"></a>`decl_`

```sml
datatype decl_ =
    DSig of name list * ty option * ty
  | DDefaultSig of name list * ty option * ty
  | DFixity of fixity * lit option * qop list
  | DFun of funlhs * rhs
  | DPat of pat * rhs
  | DType of name * binder list * ty
  | DKindSig of name list * kind
  | DData of ty option * name * binder list * constr list * deriv list
  | DNewtype of ty option * name * binder list * constr * deriv list
  | DClass of ty option * name * (binder list * fundep list) * decl list option
  | DInstance of overlap option * ty option * name * ty list * decl list option
  | DDefault of ty list
  | DForeign of {export : bool, callconv : name, safety : name option, entity : lit option, var : name, ty : ty}
  | DDeriving of strategy option * ty option * name * ty list * ty
```

The forms of a declaration.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dsig"></a>`DSig` | `name list * ty option * ty` | `v1, ..., vn :: context => t` |
| <a name="con-ddefaultsig"></a>`DDefaultSig` | `name list * ty option * ty` | `default v :: context => t` in a class (DefaultSignatures) |
| <a name="con-dfixity"></a>`DFixity` | `fixity * lit option * qop list` | `infixl 6 +, -` |
| <a name="con-dfun"></a>`DFun` | `funlhs * rhs` | an equation of a function |
| <a name="con-dpat"></a>`DPat` | `pat * rhs` | a pattern binding, a variable's among them |
| <a name="con-dtype"></a>`DType` | `name * binder list * ty` | `type T a = t` |
| <a name="con-dkindsig"></a>`DKindSig` | `name list * kind` | `type T1, ..., Tn :: k`, the kinds of types of the module (StandaloneKindSignatures) |
| <a name="con-ddata"></a>`DData` | `ty option * name * binder list * constr list * deriv list` | `data`, with its deriving clauses |
| <a name="con-dnewtype"></a>`DNewtype` | `ty option * name * binder list * constr * deriv list` | `newtype`, with its deriving clauses |
| <a name="con-dclass"></a>`DClass` | `ty option * name * (binder list * fundep list) * decl list option` |  |
| <a name="con-dinstance"></a>`DInstance` | `overlap option * ty option * name * ty list * decl list option` | `class context => C a where ds`; `C a b` under MultiParamTypeClasses, and `C a b \| a -> b` under FunctionalDependencies |
| <a name="con-ddefault"></a>`DDefault` | `ty list` | `instance context => C t where ds`; `C t u` under MultiParamTypeClasses, and a pragma of overlap after `instance`<br><br>`default (t1, ..., tn)` |
| <a name="con-dforeign"></a>`DForeign` | `{export : bool, callconv : name, safety : name option, entity : lit option, var : name, ty : ty}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dforeign.export"></a>`export` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dforeign.callconv"></a>`callconv` | `name` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dforeign.safety"></a>`safety` | `name option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dforeign.entity"></a>`entity` | `lit option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dforeign.var"></a>`var` | `name` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dforeign.ty"></a>`ty` | `ty` |  |
| <a name="con-dderiving"></a>`DDeriving` | `strategy option * ty option * name * ty list * ty` | Haskell 2010's `foreign import callconv [safety] [entity] var :: ftype` and `foreign export callconv [entity] var :: ftype` (8.4): the calling convention and the safety as written, the entity a string |

`deriving [strategy] instance context => C t` (StandaloneDeriving); `C u t`
under MultiParamTypeClasses, the class's arguments before the type's

### <a name="type-fixity"></a>`fixity`

```sml
datatype fixity = Infix | Infixl | Infixr
```

The associativity of a fixity declaration.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-infix"></a>`Infix` |  |  |
| <a name="con-infixl"></a>`Infixl` |  |  |
| <a name="con-infixr"></a>`Infixr` |  |  |

### <a name="type-overlap"></a>`overlap`

```sml
datatype overlap = Overlappable | Overlapping | Overlaps | Incoherent
```

The pragma of an instance that may overlap another: `{-# OVERLAPPABLE #-}`
and the rest, GHC's.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-overlappable"></a>`Overlappable` |  |  |
| <a name="con-overlapping"></a>`Overlapping` |  |  |
| <a name="con-overlaps"></a>`Overlaps` |  |  |
| <a name="con-incoherent"></a>`Incoherent` |  |  |

### <a name="type-fundep"></a>`fundep`

```sml
datatype fundep = FunDep of name list * name list
```

A functional dependency of a class: `a1 ... ak -> b1 ... bm`, the
parameters that determine and those they determine.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fundep"></a>`FunDep` | `name list * name list` |  |

### <a name="type-constr"></a>`constr`

```sml
datatype constr = C of ann * constr_
```

A constructor of `data` or `newtype`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-c"></a>`C` | `ann * constr_` |  |

### <a name="type-constr_"></a>`constr_`

```sml
datatype constr_ =
    CPlain of name * (strictness * ty) list
  | CInfix of (strictness * ty) * name * (strictness * ty)
  | CRec of name * field list
  | CEx of name list * ty option * constr
```

The forms of a constructor.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cplain"></a>`CPlain` | `name * (strictness * ty) list` | `K t1 ... tn`, each argument with its mark |
| <a name="con-cinfix"></a>`CInfix` | `(strictness * ty) * name * (strictness * ty)` | `t1 :+ t2` |
| <a name="con-crec"></a>`CRec` | `name * field list` | `K {f1, f2 :: t, ...}` |
| <a name="con-cex"></a>`CEx` | `name list * ty option * constr` | M25: `forall a ... . context => K t ...`, existential |

### <a name="type-field"></a>`field`

```sml
datatype field = Field of ann * name list * strictness * ty
```

The fields of a record constructor that one type has.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-field"></a>`Field` | `ann * name list * strictness * ty` |  |

### <a name="type-strictness"></a>`strictness`

```sml
datatype strictness = Strict | Lazy | Unmarked
```

How a constructor's field is marked: `!t`, strict; `~t`, lazy; or
neither.

Only StrictData allows `~t`. A field marked neither is lazy, and strict
under StrictData, as the renamer makes it (HsRename).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-strict"></a>`Strict` |  |  |
| <a name="con-lazy"></a>`Lazy` |  |  |
| <a name="con-unmarked"></a>`Unmarked` |  |  |

### <a name="type-strategy"></a>`strategy`

```sml
datatype strategy = Stock | Newtype | Anyclass | Via of ty
```

How a `deriving` clause or declaration derives (DerivingStrategies).

By the Report's scheme and DeriveFunctor's (`stock`), as an instance
of no method of its own (`anyclass`), through the newtype's
representation (`newtype`), or as another type's instance of the same
representation (`via t`, DerivingVia).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-stock"></a>`Stock` |  |  |
| <a name="con-newtype"></a>`Newtype` |  |  |
| <a name="con-anyclass"></a>`Anyclass` |  |  |
| <a name="con-via"></a>`Via` | `ty` |  |

### <a name="type-deriv"></a>`deriv`

```sml
datatype deriv = Deriv of ann * strategy option * bool * (name * ty list) list
```

A `deriving` clause: its strategy, if it names one, whether its
classes are in parentheses, and them.

Each class comes with the arguments it is given before the type's
(`deriving (C u)`, MultiParamTypeClasses).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-deriv"></a>`Deriv` | `ann * strategy option * bool * (name * ty list) list` |  |

### <a name="type-entity"></a>`entity`

```sml
datatype entity = Ent of ann * entity_
```

What an export or an import names.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ent"></a>`Ent` | `ann * entity_` |  |

### <a name="type-entity_"></a>`entity_`

```sml
datatype entity_ =
    EntVar of name
  | EntType of name * sub option
  | EntModule of name
```

The forms of an entity.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-entvar"></a>`EntVar` | `name` | a variable |
| <a name="con-enttype"></a>`EntType` | `name * sub option` | a type or a class, with its constructors, fields or methods |
| <a name="con-entmodule"></a>`EntModule` | `name` | `module M`, in an export list |

### <a name="type-sub"></a>`sub`

```sml
datatype sub = SubAll | SubList of name list
```

The constructors or methods an entity names: `(..)`, or a list.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-suball"></a>`SubAll` |  |  |
| <a name="con-sublist"></a>`SubList` | `name list` |  |

### <a name="type-import"></a>`import`

```sml
datatype import = Import of ann * {qualified : bool, module : name, as_ : name option, hiding : bool,
                                   spec : entity list option}
```

An import declaration.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-import"></a>`Import` | `ann * {qualified : bool, module : name, as_ : name option, hiding : bool, spec : entity list option}` |  |

### <a name="type-module"></a>`module`

```sml
datatype module = Module of ann * {name : name option, exports : entity list option,
                                   imports : import list, decls : decl list}
```

A module: its header, if any, its imports and its declarations. The
annotation's last token covers no byte and holds the trivia at the end
of the file.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-module"></a>`Module` | `ann * {name : name option, exports : entity list option, imports : import list, decls : decl list}` |  |

### <a name="val-qname"></a>`qname`

```sml
val qname : string * string -> qname
```

`qname (qual, name)` is the name `name` qualified by `qual`, `""` for
none.

### <a name="val-nametext"></a>`nameText`

```sml
val nameText : qname -> string
```

`nameText q` is the name as the source writes it in a variable's
place, qualified: M.x for `x` of `M`, or `+`.

### <a name="val-issymbolic"></a>`isSymbolic`

```sml
val isSymbolic : qname -> bool
```

`isSymbolic q` is whether the name of `q` is an operator's rather
than an identifier's: its first character is a symbol or `:`.

The special constructors but `:` are not.

### <a name="val-isspecial"></a>`isSpecial`

```sml
val isSpecial : qname -> bool
```

`isSpecial q` is whether `q` is one of the special constructors that
are written with brackets: `()`, `[]`, the tuples', `(->)`.

### <a name="val-spanofexp"></a><a name="val-spanofpat"></a><a name="val-spanofty"></a><a name="val-spanofdecl"></a>`spanOfExp`, `spanOfPat`, `spanOfTy`, `spanOfDecl`

```sml
val spanOfExp : exp -> HsSource.span
val spanOfPat : pat -> HsSource.span
val spanOfTy : ty -> HsSource.span
val spanOfDecl : decl -> HsSource.span
```

`spanOfExp e`, `spanOfPat p`, `spanOfTy t` and `spanOfDecl d` are the
spans of the nodes.

### <a name="val-bindername"></a>`binderName`

```sml
val binderName : binder -> name
```

`binderName b` is the type variable the binder `b` binds, bare or
with its kind.

### <a name="val-binderkind"></a>`binderKind`

```sml
val binderKind : binder -> kind option
```

`binderKind b` is the kind the binder `b` writes, `SOME k` for
`(a :: k)`, and `NONE` for a bare `a`.

---

<sub>Generated by runedoc from lib/language/haskell/ast\_sig.sml; do not edit.</sub>
