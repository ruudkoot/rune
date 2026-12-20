# structure HsAst

[Haskell front end](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **HsAst**

|  |  |
| --- | --- |
| Signature | [`HS_AST`](../sig/HS_AST.md) |
| Status | required |
| Members | 54 |
| Tests | not listed |
| Source | [lib/language/haskell/ast.sml](../../../../../lib/language/haskell/ast.sml) |

## Synopsis

```sml
structure HsAst :> HS_AST
```

## Members

What each means is on [`HS_AST`](../sig/HS_AST.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`alt`](../sig/HS_AST.md#type-alt) | `Alt` |
| type | [`ann`](../sig/HS_AST.md#type-ann) | `{span : {file : string, start : int, stop : int}, toks : tok list}` |
| datatype | [`binder`](../sig/HS_AST.md#type-binder) | `Bare` &#124; `Kinded` |
| datatype | [`constr`](../sig/HS_AST.md#type-constr) | `C` |
| datatype | [`constr_`](../sig/HS_AST.md#type-constr_) | `CPlain` &#124; `CInfix` &#124; `CRec` &#124; `CEx` |
| datatype | [`decl`](../sig/HS_AST.md#type-decl) | `D` |
| datatype | [`decl_`](../sig/HS_AST.md#type-decl_) | `DSig` &#124; `DDefaultSig` &#124; `DFixity` &#124; `DFun` &#124; `DPat` &#124; `DType` &#124; `DKindSig` &#124; `DData` &#124; `DNewtype` &#124; `DClass` &#124; `DInstance` &#124; `DDefault` &#124; `DForeign` &#124; `DDeriving` |
| datatype | [`deriv`](../sig/HS_AST.md#type-deriv) | `Deriv` |
| datatype | [`entity`](../sig/HS_AST.md#type-entity) | `Ent` |
| datatype | [`entity_`](../sig/HS_AST.md#type-entity_) | `EntVar` &#124; `EntType` &#124; `EntModule` |
| datatype | [`exp`](../sig/HS_AST.md#type-exp) | `E` |
| datatype | [`exp_`](../sig/HS_AST.md#type-exp_) | `EVar` &#124; `ECon` &#124; `ELit` &#124; `EApp` &#124; `ESeq` &#124; `ELam` &#124; `ELet` &#124; `EIf` &#124; `ECase` &#124; `EDo` &#124; `ETuple` &#124; `EParen` &#124; `EList` &#124; `EEnum` &#124; `EComp` &#124; `ELeftSec` &#124; `ERightSec` &#124; `ERecCon` &#124; `ERecUpd` &#124; `ESig` &#124; `ELamCase` &#124; `ELamCases` &#124; `ETupleSec` &#124; `EParComp` &#124; `EPostfixSec` &#124; `EPrefixNeg` &#124; `EPun` &#124; `ERecWild` &#124; `ETyApp` &#124; `EMultiIf` &#124; `EQualDo` |
| datatype | [`expitem`](../sig/HS_AST.md#type-expitem) | `EA` &#124; `EO` &#124; `ENeg` |
| datatype | [`field`](../sig/HS_AST.md#type-field) | `Field` |
| datatype | [`fixity`](../sig/HS_AST.md#type-fixity) | `Infix` &#124; `Infixl` &#124; `Infixr` |
| datatype | [`fundep`](../sig/HS_AST.md#type-fundep) | `FunDep` |
| datatype | [`funlhs`](../sig/HS_AST.md#type-funlhs) | `F` |
| datatype | [`funlhs_`](../sig/HS_AST.md#type-funlhs_) | `FPrefix` &#124; `FInfix` &#124; `FParen` |
| datatype | [`guard`](../sig/HS_AST.md#type-guard) | `Guard` |
| datatype | [`import`](../sig/HS_AST.md#type-import) | `Import` |
| datatype | [`kind`](../sig/HS_AST.md#type-kind) | `K` |
| datatype | [`kind_`](../sig/HS_AST.md#type-kind_) | `KStar` &#124; `KFun` &#124; `KParen` &#124; `KCon` |
| datatype | [`lit`](../sig/HS_AST.md#type-lit) | `Lit` |
| datatype | [`lit_`](../sig/HS_AST.md#type-lit_) | `LInt` &#124; `LFloat` &#124; `LChar` &#124; `LString` |
| datatype | [`module`](../sig/HS_AST.md#type-module) | `Module` |
| datatype | [`name`](../sig/HS_AST.md#type-name) | `Name` |
| datatype | [`overlap`](../sig/HS_AST.md#type-overlap) | `Overlappable` &#124; `Overlapping` &#124; `Overlaps` &#124; `Incoherent` |
| datatype | [`pat`](../sig/HS_AST.md#type-pat) | `P` |
| datatype | [`pat_`](../sig/HS_AST.md#type-pat_) | `PVar` &#124; `PWild` &#124; `PLit` &#124; `PNegLit` &#124; `PCon` &#124; `PRec` &#124; `PTuple` &#124; `PList` &#124; `PParen` &#124; `PAs` &#124; `PLazy` &#124; `PBang` &#124; `PNPlusK` &#124; `PSeq` &#124; `PJux` &#124; `PPun` &#124; `PRecWild` &#124; `PSig` &#124; `PView` &#124; `POr` |
| datatype | [`patitem`](../sig/HS_AST.md#type-patitem) | `PA` &#124; `PO` |
| type | [`qname`](../sig/HS_AST.md#type-qname) | `{name : string, qual : string}` |
| datatype | [`qop`](../sig/HS_AST.md#type-qop) | `VarOp` &#124; `ConOp` |
| datatype | [`rhs`](../sig/HS_AST.md#type-rhs) | `Rhs` |
| datatype | [`rhs_`](../sig/HS_AST.md#type-rhs_) | `Plain` &#124; `Guarded` |
| datatype | [`stmt`](../sig/HS_AST.md#type-stmt) | `S` |
| datatype | [`stmt_`](../sig/HS_AST.md#type-stmt_) | `SBind` &#124; `SLet` &#124; `SExp` |
| datatype | [`strategy`](../sig/HS_AST.md#type-strategy) | `Stock` &#124; `Newtype` &#124; `Anyclass` &#124; `Via` |
| datatype | [`strictness`](../sig/HS_AST.md#type-strictness) | `Strict` &#124; `Lazy` &#124; `Unmarked` |
| datatype | [`sub`](../sig/HS_AST.md#type-sub) | `SubAll` &#124; `SubList` |
| type | [`tok`](../sig/HS_AST.md#type-tok) | `{start : int, stop : int, trivia : {kind : HsToken.trivia, start : int, stop : int} list}` |
| datatype | [`ty`](../sig/HS_AST.md#type-ty) | `T` |
| datatype | [`ty_`](../sig/HS_AST.md#type-ty_) | `TVar` &#124; `TCon` &#124; `TApp` &#124; `TFun` &#124; `TList` &#124; `TTuple` &#124; `TParen` &#124; `TSig` &#124; `TForall` &#124; `TSeq` |
| datatype | [`tyitem`](../sig/HS_AST.md#type-tyitem) | `TA` &#124; `TO` |
| val | [`binderKind`](../sig/HS_AST.md#val-binderkind) | `binder -> kind option` |
| val | [`binderName`](../sig/HS_AST.md#val-bindername) | `binder -> name` |
| val | [`isSpecial`](../sig/HS_AST.md#val-isspecial) | `qname -> bool` |
| val | [`isSymbolic`](../sig/HS_AST.md#val-issymbolic) | `qname -> bool` |
| val | [`nameText`](../sig/HS_AST.md#val-nametext) | `qname -> string` |
| val | [`noAnn`](../sig/HS_AST.md#val-noann) | `ann` |
| val | [`qname`](../sig/HS_AST.md#val-qname) | `string * string -> qname` |
| val | [`spanOfDecl`](../sig/HS_AST.md#val-spanofdecl) | `decl -> {file : string, start : int, stop : int}` |
| val | [`spanOfExp`](../sig/HS_AST.md#val-spanofexp) | `exp -> {file : string, start : int, stop : int}` |
| val | [`spanOfPat`](../sig/HS_AST.md#val-spanofpat) | `pat -> {file : string, start : int, stop : int}` |
| val | [`spanOfTy`](../sig/HS_AST.md#val-spanofty) | `ty -> {file : string, start : int, stop : int}` |

---

<sub>Generated by runedoc from lib/language/haskell/ast.sml; do not edit.</sub>
