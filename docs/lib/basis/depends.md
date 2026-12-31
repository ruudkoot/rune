# What depends on what

[The Standard ML Basis Library](README.md)

A node is a source file of the library (named by the modules it declares, or a family such as the
five of `Int8`), with a structure and the sole signature it implements merged into one node
`Str : SIG` (or `Name` when both have the same name) whenever merging keeps the graph acyclic.
An arrow from one node to another means that the first needs the second to compile, as the
library's index records it. An arrow that a path of other arrows already implies is left out, so
that what is left is the shape of the library and not a wall of lines: the 663 requirements across 170 files become 134 nodes and 226 arrows.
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
  a8["Concurrency<br>(2)"]
  a8 -- 1 --> a5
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
  n83["SML90"]
```

It also needs Input and output (1).

## Text and characters

```mermaid
flowchart TD
  n1["StringCvt"]
  n2["Bool : BOOL"]
  n20["Char"]
  n21["String"]
  n30(["SUBSTRING"])
  n31["Substring"]
  n59["Text"]
  n74["Byte : BYTE"]
  n98(["CHAR"])
  n115(["STRING"])
  n116(["STRING_CVT"])
  n122(["TEXT"])
  n130["Wide* (8)"]
  n131["WideStringCvt"]
  n132["WideText"]
  n2 --> n1
  n21 --> n20
  n31 --> n30
  n31 --> n21
  n98 --> n21
  n115 --> n21
  n122 --> n98
  n122 --> n115
  n122 --> n30
  n130 --> n98
  n130 --> n115
  n130 --> n30
  n131 --> n116
  n131 --> n130
  n132 --> n130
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
  n36["PackWord* (6)"]
  n37["PackReal* (4)"]
  n60["Position"]
  n101(["INT_INF"])
  n102(["MATH"])
  n110(["PACK_REAL"])
  n111(["PACK_WORD"])
  n121(["REAL"])
  n127["Real32"]
  n128["PackReal32Big<br>PackReal32Little"]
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
  n37 --> n23
  n37 --> n36
  n60 --> n16
  n101 --> n12
  n101 --> n9
  n121 --> n23
  n121 --> n102
  n127 --> n121
  n127 --> n9
  n128 --> n127
  n128 --> n36
  n128 --> n19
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
  n32["CharVectorSlice"]
  n33["Word8Vector<br>Word8VectorSlice"]
  n34["Word8Array"]
  n35["Word8ArraySlice"]
  n38["CharArray"]
  n39["CharArraySlice"]
  n40["Array2 : ARRAY2"]
  n41(["MONO_ARRAY2"])
  n42["CharArray2"]
  n43["Word8Array2"]
  n44["Bool* (5)"]
  n45["Int* (5)"]
  n46["Int8* (5)"]
  n47["Int16* (5)"]
  n48["Int32* (5)"]
  n49["LargeInt* (5)"]
  n50["Word* (5)"]
  n51["Word16* (5)"]
  n52["Word32* (5)"]
  n53["Real* (5)"]
  n54["Int64* (5)"]
  n55["Word64* (5)"]
  n56["LargeWord* (5)"]
  n57["LargeReal* (5)"]
  n58["Real64* (5)"]
  n129["Real32* (5)"]
  n25 --> n24
  n26 --> n24
  n27 --> n25
  n27 --> n26
  n29 --> n28
  n32 --> n29
  n33 --> n28
  n34 --> n33
  n35 --> n34
  n38 --> n29
  n39 --> n38
  n39 --> n32
  n40 --> n25
  n41 --> n40
  n42 --> n29
  n42 --> n41
  n43 --> n41
  n43 --> n33
  n44 --> n28
  n44 --> n41
  n45 --> n28
  n45 --> n41
  n46 --> n28
  n46 --> n41
  n47 --> n28
  n47 --> n41
  n48 --> n28
  n48 --> n41
  n49 --> n28
  n49 --> n41
  n50 --> n28
  n50 --> n41
  n51 --> n28
  n51 --> n41
  n52 --> n28
  n52 --> n41
  n53 --> n28
  n53 --> n41
  n54 --> n28
  n54 --> n41
  n55 --> n28
  n55 --> n41
  n56 --> n55
  n57 --> n53
  n58 --> n53
  n129 --> n28
  n129 --> n41
```

It also needs Lists and options (2), Text and characters (3), Numbers (10).

## The operating system

```mermaid
flowchart TD
  n61["Time : TIME"]
  n62["Timer : TIMER"]
  n63["Date : DATE"]
  n64["OS"]
  n70["Posix : POSIX"]
  n76["NetHostDB<br>NetProtDB<br>NetServDB"]
  n77["Socket : SOCKET"]
  n78["INetSock<br>UnixSock<br>GenericSock"]
  n79["INet6Sock : INET6_SOCK"]
  n80["Unix : UNIX"]
  n81["Windows : WINDOWS"]
  n82["CommandLine : COMMAND_LINE"]
  n93["NetSys : NET_SYS"]
  n97(["BIT_FLAGS"])
  n99(["GENERIC_SOCK"])
  n100(["INET_SOCK"])
  n103(["NET_HOST_DB"])
  n104(["NET_PROT_DB"])
  n105(["NET_SERV_DB"])
  n106(["OS_FILE_SYS"])
  n107(["OS_IO"])
  n108(["OS_PATH"])
  n109(["OS_PROCESS"])
  n112(["POSIX_PROC_ENV"])
  n113(["POSIX_SIGNAL"])
  n114(["POSIX_SYS_DB"])
  n118(["UNIX_SOCK"])
  n119(["POSIX_TTY"])
  n120(["POSIX_IO"])
  n124(["POSIX_PROCESS"])
  n125(["POSIX_FILE_SYS"])
  n126(["POSIX_ERROR"])
  n62 --> n61
  n63 --> n61
  n64 --> n106
  n64 --> n107
  n64 --> n108
  n64 --> n109
  n70 --> n126
  n70 --> n125
  n70 --> n120
  n70 --> n124
  n70 --> n112
  n70 --> n113
  n70 --> n114
  n70 --> n119
  n77 --> n76
  n77 --> n64
  n78 --> n77
  n79 --> n77
  n80 --> n70
  n81 --> n70
  n93 --> n77
  n99 --> n77
  n100 --> n77
  n106 --> n61
  n107 --> n61
  n109 --> n61
  n112 --> n61
  n118 --> n77
  n119 --> n97
  n120 --> n97
  n124 --> n97
  n124 --> n64
  n125 --> n97
  n125 --> n64
  n126 --> n64
```

It also needs Numbers (8), Text and characters (4), Lists and options (2), Sequences (1), Input and output (6).

## Input and output

```mermaid
flowchart TD
  n65["IO"]
  n66(["PRIM_IO"])
  n67(["STREAM_IO"])
  n68["TextPrimIO"]
  n69["BinPrimIO"]
  n71(["IMPERATIVE_IO"])
  n72["PrimIO<br>StreamIO<br>ImperativeIO"]
  n73["TextIO"]
  n75["BinIO"]
  n96(["BIN_IO"])
  n117(["TEXT_STREAM_IO"])
  n123(["TEXT_IO"])
  n133["WideTextPrimIO<br>WideTextIO"]
  n67 --> n65
  n68 --> n65
  n69 --> n65
  n71 --> n67
  n72 --> n71
  n72 --> n66
  n73 --> n67
  n73 --> n66
  n73 --> n68
  n75 --> n69
  n75 --> n67
  n75 --> n66
  n96 --> n69
  n96 --> n71
  n117 --> n67
  n123 --> n117
  n133 --> n73
```

It also needs The operating system (3), Numbers (5), Sequences (3), Lists and options (3), Text and characters (2).

## The runtime

```mermaid
flowchart TD
  n84["Runtime : RUNTIME"]
  n87["Dynamic : DYNAMIC"]
  n88["Compiler : COMPILER"]
  n89["Terminal : TERMINAL"]
  n90["Subprocess : SUBPROCESS"]
  n91["Pty : PTY"]
  n92["Shm : SHM"]
  n94["Repl : REPL"]
  n95["Display : DISPLAY"]
  n87 --> n84
  n91 --> n90
```

It also needs Input and output (1), Text and characters (2), The language (2), Sequences (3), Numbers (4), The operating system (2).

## Concurrency

```mermaid
flowchart TD
  n85["Atomic : ATOMIC"]
  n86["Fiber : FIBER"]
```

It also needs The operating system (1).

---

<sub>Generated by runedoc from the library's index; do not edit.</sub>
