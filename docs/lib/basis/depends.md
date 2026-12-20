# What depends on what

[The Standard ML Basis Library](README.md)

A node is one file of the library, named by the modules it declares; a family of structures that
one file declares, such as the five of `Int8`, is one node. An arrow from one node to another
means that the first needs the second to compile, as the library's index records it. An arrow
that a path of other arrows already implies is left out, so that what is left is the shape of the
library and not a wall of lines: the 649 requirements between the 166 files become 280 arrows.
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
  a0["The language<br>(4)"]
  a1["Text and characters<br>(17)"]
  a2["Lists and options<br>(6)"]
  a3["Numbers<br>(27)"]
  a4["Sequences<br>(37)"]
  a5["The operating system<br>(43)"]
  a6["Input and output<br>(14)"]
  a7["The runtime<br>(18)"]
  a6 -- 3 --> a2
  a6 -- 5 --> a3
  a6 -- 3 --> a4
  a6 -- 2 --> a1
  a6 -- 3 --> a5
  a3 -- 2 --> a2
  a3 -- 3 --> a4
  a3 -- 4 --> a1
  a4 -- 2 --> a2
  a4 -- 10 --> a3
  a4 -- 3 --> a1
  a1 -- 1 --> a2
  a1 -- 1 --> a3
  a1 -- 6 --> a4
  a0 -- 1 --> a6
  a5 -- 12 --> a6
  a5 -- 2 --> a2
  a5 -- 11 --> a3
  a5 -- 2 --> a4
  a5 -- 4 --> a1
  a7 -- 2 --> a6
  a7 -- 6 --> a3
  a7 -- 5 --> a4
  a7 -- 2 --> a1
  a7 -- 3 --> a0
  a7 -- 5 --> a5
```

## The language

```mermaid
flowchart TD
  n0["General"]
  n85(["SML90"])
  n115(["GENERAL"])
  n137(["SML90"])
```

It also needs Input and output (1).

## Text and characters

```mermaid
flowchart TD
  n1["StringCvt"]
  n2["Bool"]
  n20["Char"]
  n21["String"]
  n30["Substring"]
  n59["Text"]
  n75["Byte"]
  n110(["BOOL"])
  n111(["BYTE"])
  n112(["CHAR"])
  n138(["STRING"])
  n139(["STRING_CVT"])
  n140(["SUBSTRING"])
  n150(["TEXT"])
  n162["Wide* (8)"]
  n163["WideStringCvt"]
  n164["WideText"]
  n2 --> n1
  n21 --> n20
  n30 --> n21
  n110 --> n1
  n112 --> n21
  n138 --> n21
  n150 --> n112
  n150 --> n138
  n150 --> n140
  n162 --> n112
  n162 --> n138
  n162 --> n140
  n163 --> n139
  n163 --> n162
  n164 --> n162
```

It also needs Numbers (1), Lists and options (1), Sequences (6).

## Lists and options

```mermaid
flowchart TD
  n3["Option"]
  n4["List"]
  n5["ListPair"]
  n121(["LIST"])
  n122(["LIST_PAIR"])
  n127(["OPTION"])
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
  n22["IEEEReal"]
  n23["Real<br>Math<br>LargeReal<br>Real64"]
  n35["PackWord* (6)"]
  n36["PackReal* (4)"]
  n60["Position"]
  n117(["IEEE_REAL"])
  n119(["INT_INF"])
  n123(["MATH"])
  n132(["PACK_REAL"])
  n133(["PACK_WORD"])
  n148(["REAL"])
  n159["Real32"]
  n160["PackReal32Big<br>PackReal32Little"]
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
  n60 --> n16
  n119 --> n12
  n119 --> n9
  n148 --> n23
  n148 --> n123
  n159 --> n148
  n159 --> n9
  n160 --> n159
  n160 --> n35
  n160 --> n19
```

It also needs Text and characters (4), Lists and options (2), Sequences (3).

## Sequences

```mermaid
flowchart TD
  n24["Vector"]
  n25["Array"]
  n26["VectorSlice"]
  n27["ArraySlice"]
  n28(["MONO_* (4)"])
  n29["CharVector"]
  n31["CharVectorSlice"]
  n32["Word8Vector<br>Word8VectorSlice"]
  n33["Word8Array"]
  n34["Word8ArraySlice"]
  n37["CharArray"]
  n38["CharArraySlice"]
  n39(["ARRAY2"])
  n40["Array2"]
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
  n106(["ARRAY"])
  n107(["ARRAY_SLICE"])
  n144(["VECTOR"])
  n145(["VECTOR_SLICE"])
  n161["Real32* (5)"]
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
  n39 --> n24
  n40 --> n39
  n40 --> n25
  n41 --> n40
  n42 --> n29
  n42 --> n41
  n43 --> n41
  n43 --> n32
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
  n106 --> n24
  n107 --> n25
  n107 --> n26
  n145 --> n24
  n161 --> n28
  n161 --> n41
```

It also needs Lists and options (2), Text and characters (3), Numbers (10).

## The operating system

```mermaid
flowchart TD
  n61(["TIME"])
  n62["Time"]
  n63["Timer"]
  n64["Date"]
  n65(["OS"])
  n71["Posix"]
  n77["Socket"]
  n78["NetHostDB<br>NetProtDB<br>NetServDB"]
  n79["INetSock<br>UnixSock<br>GenericSock"]
  n80(["INET6_SOCK"])
  n81["INet6Sock"]
  n82["Unix"]
  n83["Windows"]
  n84["CommandLine"]
  n99(["NET_SYS"])
  n100["NetSys"]
  n109(["BIT_FLAGS"])
  n113(["COMMAND_LINE"])
  n114(["DATE"])
  n116(["GENERIC_SOCK"])
  n118(["INET_SOCK"])
  n124(["NET_HOST_DB"])
  n125(["NET_PROT_DB"])
  n126(["NET_SERV_DB"])
  n128(["OS_FILE_SYS"])
  n129(["OS_IO"])
  n130(["OS_PATH"])
  n131(["OS_PROCESS"])
  n134(["POSIX_PROC_ENV"])
  n135(["POSIX_SIGNAL"])
  n136(["POSIX_SYS_DB"])
  n142(["TIMER"])
  n143(["UNIX_SOCK"])
  n146(["POSIX_TTY"])
  n147(["POSIX_IO"])
  n149(["OS"])
  n152(["WINDOWS"])
  n153(["UNIX"])
  n154(["SOCKET"])
  n155(["POSIX_PROCESS"])
  n156(["POSIX_FILE_SYS"])
  n157(["POSIX_ERROR"])
  n158(["POSIX"])
  n62 --> n61
  n63 --> n62
  n64 --> n62
  n65 --> n62
  n77 --> n62
  n79 --> n78
  n79 --> n77
  n80 --> n77
  n81 --> n77
  n82 --> n149
  n82 --> n65
  n82 --> n71
  n83 --> n149
  n83 --> n65
  n83 --> n71
  n99 --> n149
  n99 --> n65
  n99 --> n77
  n100 --> n77
  n114 --> n62
  n116 --> n77
  n118 --> n78
  n118 --> n77
  n128 --> n62
  n129 --> n62
  n131 --> n62
  n134 --> n62
  n142 --> n62
  n143 --> n77
  n146 --> n109
  n147 --> n109
  n149 --> n128
  n149 --> n129
  n149 --> n130
  n149 --> n131
  n152 --> n109
  n152 --> n149
  n152 --> n65
  n153 --> n149
  n153 --> n65
  n154 --> n78
  n154 --> n149
  n154 --> n65
  n155 --> n109
  n155 --> n149
  n155 --> n65
  n156 --> n109
  n156 --> n149
  n156 --> n65
  n157 --> n149
  n157 --> n65
  n158 --> n157
  n158 --> n156
  n158 --> n147
  n158 --> n155
  n158 --> n134
  n158 --> n135
  n158 --> n136
  n158 --> n146
```

It also needs Numbers (11), Text and characters (4), Lists and options (2), Input and output (12), Sequences (2).

## Input and output

```mermaid
flowchart TD
  n66(["IO"])
  n67(["PRIM_IO"])
  n68(["STREAM_IO"])
  n69["TextPrimIO"]
  n70["BinPrimIO"]
  n72(["IMPERATIVE_IO"])
  n73["PrimIO<br>StreamIO<br>ImperativeIO"]
  n74["TextIO"]
  n76["BinIO"]
  n108(["BIN_IO"])
  n120(["IO"])
  n141(["TEXT_STREAM_IO"])
  n151(["TEXT_IO"])
  n165["WideTextPrimIO<br>WideTextIO"]
  n68 --> n120
  n68 --> n66
  n69 --> n120
  n69 --> n66
  n70 --> n120
  n70 --> n66
  n72 --> n68
  n73 --> n72
  n73 --> n67
  n74 --> n68
  n74 --> n67
  n74 --> n69
  n76 --> n70
  n76 --> n68
  n76 --> n67
  n108 --> n70
  n108 --> n72
  n141 --> n68
  n151 --> n141
  n165 --> n74
```

It also needs The operating system (3), Numbers (5), Sequences (3), Lists and options (3), Text and characters (2).

## The runtime

```mermaid
flowchart TD
  n86(["RUNTIME"])
  n87["Runtime"]
  n88(["DYNAMIC"])
  n89["Dynamic"]
  n90(["COMPILER"])
  n91(["TERMINAL"])
  n92["Terminal"]
  n93(["SUBPROCESS"])
  n94["Subprocess"]
  n95(["PTY"])
  n96["Pty"]
  n97(["SHM"])
  n98["Shm"]
  n101["Compiler"]
  n102(["REPL"])
  n103["Repl"]
  n104(["DISPLAY"])
  n105["Display"]
  n89 --> n88
  n89 --> n87
  n95 --> n94
```

It also needs Input and output (2), Sequences (5), Text and characters (2), The language (3), The operating system (5), Numbers (6).

---

<sub>Generated by runedoc from the library's index; do not edit.</sub>
