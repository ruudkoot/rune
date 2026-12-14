# What depends on what

[Haskell 98 front end](README.md)

A node is one file of the library, named by the modules it declares; a family of structures that
one file declares, such as the five of `Int8`, is one node. An arrow from one node to another
means that the first needs the second to compile, as the library's index records it. An arrow
that a path of other arrows already implies is left out, so that what is left is the shape of the
library and not a wall of lines: the 296 requirements between the 94 files become 135 arrows.
The order in which the library loads its files makes the graph acyclic: every arrow points at a
file that is compiled earlier.

A rounded node declares signatures, a square one structures. The library writes its structures
first and the signatures of the specification after them, so an arrow from a signature to a
structure means that the signature's text names that structure's types, as `STREAM_IO` names
those of `TextPrimIO`; the structure is bound to the signature later still, in a seal file, which
is no part of this graph.

## The areas

How the areas of the library rest on each other; the number on an arrow is how many files of the
one need a file of the other.

```mermaid
flowchart LR
  a0["Languages<br>(92)"]
  a1["Collections<br>(2)"]
  a0 -- 5 --> a1
```

## Languages

```mermaid
flowchart TD
  n0(["HS_SOURCE"])
  n1["HsSource"]
  n2(["HS_CHAR"])
  n3["HsChar"]
  n4(["HS_TOKEN"])
  n5["HsToken"]
  n6(["HS_LITERATE"])
  n7["HsLiterate"]
  n8(["HS_CPP"])
  n9["HsCpp"]
  n10(["HS_LANGUAGE"])
  n11["HsLanguage"]
  n12(["HS_LIBRARY_NAMES"])
  n13["HsLibraryNames"]
  n14(["HS_HEADER"])
  n15["HsHeader"]
  n16(["HS_LEXER"])
  n17["HsLexer"]
  n18(["HS_LAYOUT"])
  n19["HsLayout"]
  n20(["HS_AST"])
  n21["HsAst"]
  n22(["HS_PARSER"])
  n23["HsParser"]
  n24(["HS_PRINT"])
  n25["HsPrint"]
  n26(["HS_DUMP"])
  n27["HsDump"]
  n28(["HS_USAGE"])
  n29["HsUsage"]
  n32(["HS_MODULES"])
  n33["HsModules"]
  n34(["HS_FOREIGN"])
  n35["HsForeign"]
  n36(["HS_FIXITY"])
  n37["HsFixity"]
  n38(["HS_RENAME"])
  n39["HsRename"]
  n40(["HS_SCC"])
  n41["HsScc"]
  n42(["HS_TYPES"])
  n43["HsTypes"]
  n44(["HS_CLASSES"])
  n45["HsClasses"]
  n46(["HS_EVIDENCE"])
  n47["HsEvidence"]
  n48(["HS_KINDS"])
  n49["HsKinds"]
  n50(["HS_DERIVE"])
  n51["HsDerive"]
  n52(["HS_INFER"])
  n53["HsInfer"]
  n54(["HS_MOD_IFACE"])
  n55["HsModIface"]
  n56(["HS_IFACE"])
  n57["HsIface"]
  n58(["CORE"])
  n59["Core"]
  n60(["CORE_TEXT"])
  n61["CoreText"]
  n62(["CORE_UNITS"])
  n63["CoreUnits"]
  n64(["CORE_PRIM_FAMILY"])
  n65["CorePrimFamily"]
  n66(["CORE_PRIM"])
  n67["CorePrim"]
  n68(["CORE_RUNTIME"])
  n69["CoreRuntime"]
  n70(["CORE_LINT"])
  n71["CoreLint"]
  n72(["CORE_INTERP"])
  n73["CoreInterp"]
  n74(["CORE_GEN"])
  n75["CoreGen"]
  n76(["CORE_TO_MID"])
  n77["CoreToMid"]
  n78(["CORE_STRICT"])
  n79["CoreStrict"]
  n80(["CORE_SIMPLIFY"])
  n81["CoreSimplify"]
  n82(["HS_LINT"])
  n83["HsLint"]
  n84(["HS_DS_CORE"])
  n85["HsDsCore"]
  n86(["HS_DS_ENV"])
  n87["HsDsEnv"]
  n88(["HS_DS_FOREIGN"])
  n89["HsDsForeign"]
  n90(["HS_MATCH"])
  n91["HsMatch"]
  n92(["HS_DESUGAR"])
  n93["HsDesugar"]
  n1 --> n0
  n3 --> n2
  n5 --> n4
  n7 --> n6
  n7 --> n1
  n8 --> n1
  n9 --> n8
  n9 --> n7
  n11 --> n10
  n13 --> n12
  n15 --> n14
  n15 --> n3
  n16 --> n11
  n16 --> n5
  n17 --> n16
  n17 --> n3
  n17 --> n1
  n18 --> n11
  n18 --> n1
  n18 --> n5
  n19 --> n18
  n20 --> n1
  n20 --> n5
  n21 --> n20
  n21 --> n3
  n22 --> n21
  n22 --> n17
  n23 --> n22
  n23 --> n19
  n23 --> n7
  n24 --> n21
  n25 --> n24
  n26 --> n21
  n27 --> n26
  n29 --> n28
  n32 --> n21
  n32 --> n11
  n33 --> n32
  n33 --> n29
  n34 --> n21
  n35 --> n34
  n36 --> n21
  n37 --> n36
  n38 --> n33
  n39 --> n38
  n39 --> n35
  n41 --> n40
  n43 --> n42
  n44 --> n43
  n45 --> n44
  n45 --> n29
  n46 --> n1
  n46 --> n43
  n47 --> n46
  n47 --> n45
  n48 --> n21
  n48 --> n11
  n48 --> n43
  n49 --> n48
  n49 --> n33
  n49 --> n41
  n50 --> n21
  n51 --> n50
  n51 --> n33
  n52 --> n47
  n52 --> n49
  n53 --> n52
  n53 --> n51
  n53 --> n35
  n54 --> n53
  n55 --> n54
  n56 --> n55
  n57 --> n56
  n59 --> n58
  n60 --> n59
  n61 --> n60
  n62 --> n59
  n63 --> n62
  n63 --> n61
  n65 --> n64
  n66 --> n59
  n66 --> n65
  n67 --> n66
  n67 --> n61
  n68 --> n59
  n69 --> n68
  n69 --> n61
  n70 --> n59
  n71 --> n70
  n71 --> n67
  n72 --> n59
  n73 --> n72
  n73 --> n67
  n74 --> n59
  n75 --> n74
  n75 --> n61
  n76 --> n59
  n77 --> n76
  n77 --> n67
  n78 --> n59
  n79 --> n78
  n79 --> n67
  n79 --> n13
  n80 --> n59
  n80 --> n13
  n81 --> n80
  n81 --> n79
  n82 --> n59
  n82 --> n53
  n82 --> n13
  n83 --> n82
  n84 --> n59
  n85 --> n61
  n85 --> n84
  n86 --> n85
  n86 --> n53
  n87 --> n86
  n88 --> n59
  n88 --> n35
  n89 --> n88
  n89 --> n85
  n90 --> n87
  n91 --> n90
  n92 --> n59
  n92 --> n53
  n93 --> n67
  n93 --> n92
  n93 --> n89
  n93 --> n91
```

It also needs Collections (5).

## Collections

```mermaid
flowchart TD
  n30(["HS_STRING_MAP"])
  n31["HsStringMap"]
  n31 --> n30
```

---

<sub>Generated by runedoc from the library's index; do not edit.</sub>
