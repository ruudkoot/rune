# What depends on what

[The Standard ML Basis Library](README.md)

A node is a source file of the library (named by the modules it declares, or a family such as the
five of `Int8`), with a structure and the sole signature it implements merged into one node
`Str : SIG` (or `Name` when both have the same name) whenever merging keeps the graph acyclic.
An arrow from one node to another means that the first needs the second to compile, as the
library's index records it. An arrow that a path of other arrows already implies is left out, so
that what is left is the shape of the library and not a wall of lines: the 648 requirements across 166 files become 132 nodes and 224 arrows.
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
  a0["The language<br>(2)"]
  a1["Text and characters<br>(15)"]
  a2["Lists and options<br>(3)"]
  a3["Numbers<br>(26)"]
  a4["Sequences<br>(32)"]
  a5["The operating system<br>(32)"]
  a6["Input and output<br>(13)"]
  a7["The runtime<br>(9)"]
  a6 -- 3 --> a2
  a6 -- 5 --> a3
  a6 -- 3 --> a4
  a6 -- 2 --> a1
  a6 -- 3 --> a5
  a3 -- 2 --> a2
  a3 -- 3 --> a4
  a3 -- 3 --> a1
  a4 -- 2 --> a2
  a4 -- 10 --> a3
  a4 -- 3 --> a1
  a1 -- 1 --> a2
  a1 -- 1 --> a3
  a1 -- 5 --> a4
  a0 -- 1 --> a6
  a5 -- 6 --> a6
  a5 -- 2 --> a2
  a5 -- 8 --> a3
  a5 -- 1 --> a4
  a5 -- 4 --> a1
  a7 -- 1 --> a6
  a7 -- 4 --> a3
  a7 -- 3 --> a4
  a7 -- 2 --> a1
  a7 -- 2 --> a0
  a7 -- 2 --> a5
```

## The language

```mermaid
flowchart TD
  n0["General : GENERAL"]
  n82["SML90"]
```

It also needs Input and output (1).

## Text and characters

```mermaid
flowchart TD
  n1["StringCvt"]
  n2["Bool : BOOL"]
  n20["Char"]
  n21["String"]
  n30["Substring"]
  n58["Text"]
  n73["Byte : BYTE"]
  n95(["CHAR"])
  n112(["STRING"])
  n113(["STRING_CVT"])
  n114(["SUBSTRING"])
  n120(["TEXT"])
  n128["Wide* (8)"]
  n129["WideStringCvt"]
  n130["WideText"]
  n2 --> n1
  n21 --> n20
  n30 --> n21
  n95 --> n21
  n112 --> n21
  n120 --> n95
  n120 --> n112
  n120 --> n114
  n128 --> n95
  n128 --> n112
  n128 --> n114
  n129 --> n113
  n129 --> n128
  n130 --> n128
```

It also needs Numbers (1), Lists and options (1), Sequences (5).

## Lists and options

```mermaid
flowchart TD
  n3["Option : OPTION"]
  n4["List : LIST"]
  n5["ListPair : LIST_PAIR"]
```

## Numbers

```mermaid
flowchart TD
  n6["IntInf<br>LargeInt"]
  n7["Int"]
  n8["Word64<br>LargeWord"]
  n9["Word"]
  n10(["WORD"])
  n11["SysWord"]
  n12(["INTEGER"])
  n13["Int8"]
  n14["Int16"]
  n15["Int32"]
  n16["Int64<br>FixedInt"]
  n17["Word8"]
  n18["Word16"]
  n19["Word32"]
  n22["IEEEReal : IEEE_REAL"]
  n23["Real<br>Math<br>LargeReal<br>Real64"]
  n35["PackWord* (6)"]
  n36["PackReal* (4)"]
  n59["Position"]
  n98(["INT_INF"])
  n99(["MATH"])
  n107(["PACK_REAL"])
  n108(["PACK_WORD"])
  n119(["REAL"])
  n125["Real32"]
  n126["PackReal32Big<br>PackReal32Little"]
  n7 --> n6
  n8 --> n7
  n9 --> n8
  n10 --> n9
  n11 --> n10
  n12 --> n7
  n13 --> n12
  n14 --> n12
  n15 --> n12
  n16 --> n12
  n17 --> n10
  n18 --> n10
  n19 --> n10
  n23 --> n22
  n23 --> n7
  n36 --> n23
  n36 --> n35
  n59 --> n16
  n98 --> n12
  n98 --> n9
  n119 --> n23
  n119 --> n99
  n125 --> n119
  n125 --> n9
  n126 --> n125
  n126 --> n35
  n126 --> n19
```

It also needs Text and characters (3), Lists and options (2), Sequences (3).

## Sequences

```mermaid
flowchart TD
  n24["Vector : VECTOR"]
  n25["Array : ARRAY"]
  n26["VectorSlice : VECTOR_SLICE"]
  n27["ArraySlice : ARRAY_SLICE"]
  n28(["MONO_* (4)"])
  n29["CharVector"]
  n31["CharVectorSlice"]
  n32["Word8Vector<br>Word8VectorSlice"]
  n33["Word8Array"]
  n34["Word8ArraySlice"]
  n37["CharArray"]
  n38["CharArraySlice"]
  n39["Array2 : ARRAY2"]
  n40(["MONO_ARRAY2"])
  n41["CharArray2"]
  n42["Word8Array2"]
  n43["Bool* (5)"]
  n44["Int* (5)"]
  n45["Int8* (5)"]
  n46["Int16* (5)"]
  n47["Int32* (5)"]
  n48["LargeInt* (5)"]
  n49["Word* (5)"]
  n50["Word16* (5)"]
  n51["Word32* (5)"]
  n52["Real* (5)"]
  n53["Int64* (5)"]
  n54["Word64* (5)"]
  n55["LargeWord* (5)"]
  n56["LargeReal* (5)"]
  n57["Real64* (5)"]
  n127["Real32* (5)"]
  n25 --> n24
  n26 --> n24
  n27 --> n25
  n27 --> n26
  n29 --> n28
  n31 --> n29
  n32 --> n28
  n33 --> n32
  n34 --> n33
  n37 --> n29
  n38 --> n37
  n38 --> n31
  n39 --> n25
  n40 --> n39
  n41 --> n29
  n41 --> n40
  n42 --> n40
  n42 --> n32
  n43 --> n28
  n43 --> n40
  n44 --> n28
  n44 --> n40
  n45 --> n28
  n45 --> n40
  n46 --> n28
  n46 --> n40
  n47 --> n28
  n47 --> n40
  n48 --> n28
  n48 --> n40
  n49 --> n28
  n49 --> n40
  n50 --> n28
  n50 --> n40
  n51 --> n28
  n51 --> n40
  n52 --> n28
  n52 --> n40
  n53 --> n28
  n53 --> n40
  n54 --> n28
  n54 --> n40
  n55 --> n54
  n56 --> n52
  n57 --> n52
  n127 --> n28
  n127 --> n40
```

It also needs Lists and options (2), Text and characters (3), Numbers (10).

## The operating system

```mermaid
flowchart TD
  n60["Time : TIME"]
  n61["Timer : TIMER"]
  n62["Date : DATE"]
  n63["OS"]
  n69["Posix : POSIX"]
  n75["Socket : SOCKET"]
  n76["NetHostDB<br>NetProtDB<br>NetServDB"]
  n77["INetSock<br>UnixSock<br>GenericSock"]
  n78["INet6Sock : INET6_SOCK"]
  n79["Unix : UNIX"]
  n80["Windows : WINDOWS"]
  n81["CommandLine : COMMAND_LINE"]
  n90["NetSys : NET_SYS"]
  n94(["BIT_FLAGS"])
  n96(["GENERIC_SOCK"])
  n97(["INET_SOCK"])
  n100(["NET_HOST_DB"])
  n101(["NET_PROT_DB"])
  n102(["NET_SERV_DB"])
  n103(["OS_FILE_SYS"])
  n104(["OS_IO"])
  n105(["OS_PATH"])
  n106(["OS_PROCESS"])
  n109(["POSIX_PROC_ENV"])
  n110(["POSIX_SIGNAL"])
  n111(["POSIX_SYS_DB"])
  n116(["UNIX_SOCK"])
  n117(["POSIX_TTY"])
  n118(["POSIX_IO"])
  n122(["POSIX_PROCESS"])
  n123(["POSIX_FILE_SYS"])
  n124(["POSIX_ERROR"])
  n61 --> n60
  n62 --> n60
  n63 --> n103
  n63 --> n104
  n63 --> n105
  n63 --> n106
  n69 --> n124
  n69 --> n123
  n69 --> n118
  n69 --> n122
  n69 --> n109
  n69 --> n110
  n69 --> n111
  n69 --> n117
  n75 --> n76
  n75 --> n63
  n77 --> n75
  n78 --> n75
  n79 --> n69
  n80 --> n69
  n90 --> n75
  n96 --> n75
  n97 --> n75
  n103 --> n60
  n104 --> n60
  n106 --> n60
  n109 --> n60
  n116 --> n75
  n117 --> n94
  n118 --> n94
  n122 --> n94
  n122 --> n63
  n123 --> n94
  n123 --> n63
  n124 --> n63
```

It also needs Numbers (8), Text and characters (4), Lists and options (2), Sequences (1), Input and output (6).

## Input and output

```mermaid
flowchart TD
  n64["IO"]
  n65(["PRIM_IO"])
  n66(["STREAM_IO"])
  n67["TextPrimIO"]
  n68["BinPrimIO"]
  n70(["IMPERATIVE_IO"])
  n71["PrimIO<br>StreamIO<br>ImperativeIO"]
  n72["TextIO"]
  n74["BinIO"]
  n93(["BIN_IO"])
  n115(["TEXT_STREAM_IO"])
  n121(["TEXT_IO"])
  n131["WideTextPrimIO<br>WideTextIO"]
  n66 --> n64
  n67 --> n64
  n68 --> n64
  n70 --> n66
  n71 --> n70
  n71 --> n65
  n72 --> n66
  n72 --> n65
  n72 --> n67
  n74 --> n68
  n74 --> n66
  n74 --> n65
  n93 --> n68
  n93 --> n70
  n115 --> n66
  n121 --> n115
  n131 --> n72
```

It also needs The operating system (3), Numbers (5), Sequences (3), Lists and options (3), Text and characters (2).

## The runtime

```mermaid
flowchart TD
  n83["Runtime : RUNTIME"]
  n84["Dynamic : DYNAMIC"]
  n85["Compiler : COMPILER"]
  n86["Terminal : TERMINAL"]
  n87["Subprocess : SUBPROCESS"]
  n88["Pty : PTY"]
  n89["Shm : SHM"]
  n91["Repl : REPL"]
  n92["Display : DISPLAY"]
  n84 --> n83
  n88 --> n87
```

It also needs Input and output (1), Text and characters (2), The language (2), Sequences (3), Numbers (4), The operating system (2).

---

<sub>Generated by runedoc from the library's index; do not edit.</sub>
