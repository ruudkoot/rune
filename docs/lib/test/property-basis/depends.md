# What depends on what

[Property testing: the Basis Library's arbitraries](README.md)

A node is a source file of the library (named by the modules it declares, or a family such as the
five of `Int8`), with a structure and the sole signature it implements merged into one node
`Str : SIG` (or `Name` when both have the same name) whenever merging keeps the graph acyclic.
An arrow from one node to another means that the first needs the second to compile, as the
library's index records it. An arrow that a path of other arrows already implies is left out, so
that what is left is the shape of the library and not a wall of lines: the 198 requirements across 114 files become 111 nodes and 108 arrows.
The graph is acyclic.

A square node is a structure, a functor, or a merged structure-signature pair; a rounded node
is an unmerged signature-only file. Where a signature remains separate, an arrow from it to a
structure means that the signature's text names that structure's types, as `STREAM_IO` names
those of `TextPrimIO`; a seal file that binds structures to signatures later is no part of this
graph.

## The areas

How the areas rest on each other; the number on an arrow is how many nodes of the one need a
node of the other.

```mermaid
flowchart LR
  a0["Testing<br>(110)"]
  a1["Not in an area<br>(1)"]
  a1 -- 1 --> a0
```

## Testing

```mermaid
flowchart TD
  n0(["ARB_OF"])
  n1["IntegerArbFn<br>WordArbFn<br>RealArbFn<br>CharArbFn<br>StringArbFn<br>SubstringArbFn<br>MonoVectorArbFn<br>MonoArrayArbFn<br>MonoVectorSliceArbFn<br>MonoArraySliceArbFn<br>MonoArray2ArbFn"]
  n2(["DATE_ARB<br>IEEE_REAL_ARB<br>BASIS_DATA_ARB"])
  n3["TimeArb<br>DateArb<br>IEEERealArb<br>BasisDataArb<br>RandomArb"]
  n4["IntArb<br>IntInfArb<br>LargeIntArb<br>PositionArb<br>WordArb<br>Word8Arb<br>LargeWordArb<br>SysWordArb<br>RealArb<br>LargeRealArb"]
  n5["Int8Arb"]
  n6["Int16Arb"]
  n7["Int32Arb"]
  n8["Int64Arb"]
  n9["FixedIntArb"]
  n10["Word16Arb"]
  n11["Word32Arb"]
  n12["Word64Arb"]
  n13["Real32Arb"]
  n14["Real64Arb"]
  n15["CharArb<br>StringArb<br>SubstringArb<br>CharVectorArb<br>CharArrayArb<br>CharVectorSliceArb<br>CharArraySliceArb"]
  n16["WideCharArb"]
  n17["WideStringArb"]
  n18["WideSubstringArb"]
  n20["Word8* (4)"]
  n21["IntArray2Arb"]
  n22["CharArray2Arb"]
  n23["Word8Array2Arb"]
  n24["SystemArb : SYSTEM_ARB"]
  n25["INet6SockArb : INET6_SOCK_ARB"]
  n26["SML90Arb : SML90_ARB"]
  n27["BoolVectorArb"]
  n28["BoolArrayArb"]
  n29["BoolVectorSliceArb"]
  n30["BoolArraySliceArb"]
  n31["BoolArray2Arb"]
  n32["IntVectorArb"]
  n33["IntArrayArb"]
  n34["IntVectorSliceArb"]
  n35["IntArraySliceArb"]
  n36["Int8VectorArb"]
  n37["Int8ArrayArb"]
  n38["Int8VectorSliceArb"]
  n39["Int8ArraySliceArb"]
  n40["Int8Array2Arb"]
  n41["Int16VectorArb"]
  n42["Int16ArrayArb"]
  n43["Int16VectorSliceArb"]
  n44["Int16ArraySliceArb"]
  n45["Int16Array2Arb"]
  n46["Int32VectorArb"]
  n47["Int32ArrayArb"]
  n48["Int32VectorSliceArb"]
  n49["Int32ArraySliceArb"]
  n50["Int32Array2Arb"]
  n51["Int64VectorArb"]
  n52["Int64ArrayArb"]
  n53["Int64VectorSliceArb"]
  n54["Int64ArraySliceArb"]
  n55["Int64Array2Arb"]
  n56["LargeIntVectorArb"]
  n57["LargeIntArrayArb"]
  n58["LargeIntVectorSliceArb"]
  n59["LargeIntArraySliceArb"]
  n60["LargeIntArray2Arb"]
  n61["RealVectorArb"]
  n62["RealArrayArb"]
  n63["RealVectorSliceArb"]
  n64["RealArraySliceArb"]
  n65["RealArray2Arb"]
  n66["Real32VectorArb"]
  n67["Real32ArrayArb"]
  n68["Real32VectorSliceArb"]
  n69["Real32ArraySliceArb"]
  n70["Real32Array2Arb"]
  n71["Real64VectorArb"]
  n72["Real64ArrayArb"]
  n73["Real64VectorSliceArb"]
  n74["Real64ArraySliceArb"]
  n75["Real64Array2Arb"]
  n76["LargeRealVectorArb"]
  n77["LargeRealArrayArb"]
  n78["LargeRealVectorSliceArb"]
  n79["LargeRealArraySliceArb"]
  n80["LargeRealArray2Arb"]
  n81["WordVectorArb"]
  n82["WordArrayArb"]
  n83["WordVectorSliceArb"]
  n84["WordArraySliceArb"]
  n85["WordArray2Arb"]
  n86["Word16VectorArb"]
  n87["Word16ArrayArb"]
  n88["Word16VectorSliceArb"]
  n89["Word16ArraySliceArb"]
  n90["Word16Array2Arb"]
  n91["Word32VectorArb"]
  n92["Word32ArrayArb"]
  n93["Word32VectorSliceArb"]
  n94["Word32ArraySliceArb"]
  n95["Word32Array2Arb"]
  n96["Word64VectorArb"]
  n97["Word64ArrayArb"]
  n98["Word64VectorSliceArb"]
  n99["Word64ArraySliceArb"]
  n100["Word64Array2Arb"]
  n101["LargeWordVectorArb"]
  n102["LargeWordArrayArb"]
  n103["LargeWordVectorSliceArb"]
  n104["LargeWordArraySliceArb"]
  n105["LargeWordArray2Arb"]
  n106["WideCharVectorArb"]
  n107["WideCharArrayArb"]
  n108["WideCharVectorSliceArb"]
  n109["WideCharArraySliceArb"]
  n110["WideCharArray2Arb"]
  n1 --> n0
  n3 --> n0
  n3 --> n2
  n4 --> n1
  n5 --> n1
  n6 --> n1
  n7 --> n1
  n8 --> n1
  n9 --> n1
  n10 --> n1
  n11 --> n1
  n12 --> n1
  n13 --> n1
  n14 --> n1
  n15 --> n1
  n16 --> n1
  n17 --> n16
  n18 --> n17
  n20 --> n4
  n21 --> n4
  n22 --> n15
  n23 --> n4
  n26 --> n24
  n27 --> n1
  n28 --> n1
  n29 --> n27
  n30 --> n28
  n31 --> n1
  n32 --> n4
  n33 --> n4
  n34 --> n32
  n35 --> n33
  n36 --> n5
  n37 --> n5
  n38 --> n36
  n39 --> n37
  n40 --> n5
  n41 --> n6
  n42 --> n6
  n43 --> n41
  n44 --> n42
  n45 --> n6
  n46 --> n7
  n47 --> n7
  n48 --> n46
  n49 --> n47
  n50 --> n7
  n51 --> n8
  n52 --> n8
  n53 --> n51
  n54 --> n52
  n55 --> n8
  n56 --> n4
  n57 --> n4
  n58 --> n56
  n59 --> n57
  n60 --> n4
  n61 --> n4
  n62 --> n4
  n63 --> n61
  n64 --> n62
  n65 --> n4
  n66 --> n13
  n67 --> n13
  n68 --> n66
  n69 --> n67
  n70 --> n13
  n71 --> n14
  n72 --> n14
  n73 --> n71
  n74 --> n72
  n75 --> n14
  n76 --> n4
  n77 --> n4
  n78 --> n76
  n79 --> n77
  n80 --> n4
  n81 --> n4
  n82 --> n4
  n83 --> n81
  n84 --> n82
  n85 --> n4
  n86 --> n10
  n87 --> n10
  n88 --> n86
  n89 --> n87
  n90 --> n10
  n91 --> n11
  n92 --> n11
  n93 --> n91
  n94 --> n92
  n95 --> n11
  n96 --> n12
  n97 --> n12
  n98 --> n96
  n99 --> n97
  n100 --> n12
  n101 --> n4
  n102 --> n4
  n103 --> n101
  n104 --> n102
  n105 --> n4
  n106 --> n16
  n107 --> n16
  n108 --> n106
  n109 --> n107
  n110 --> n16
```

## Not in an area

```mermaid
flowchart TD
  n19["WideTextArb"]
```

It also needs Testing (1).

---

<sub>Generated by runedoc from the library's index; do not edit.</sub>
