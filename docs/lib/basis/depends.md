# What depends on what

[The Standard ML Basis Library](README.md)

A node is one file of the library, named by the modules it declares; a family of structures that
one file declares, such as the five of `Int8`, is one node. An arrow from one node to another
means that the first needs the second to compile, as the library's index records it. An arrow
that a path of other arrows already implies is left out, so that what is left is the shape of the
library and not a wall of lines: the 623 requirements between the 164 files become 275 arrows.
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
  a5["The operating system<br>(41)"]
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
  a5 -- 10 --> a3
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
  n113(["GENERAL"])
  n135(["SML90"])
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
  n108(["BOOL"])
  n109(["BYTE"])
  n110(["CHAR"])
  n136(["STRING"])
  n137(["STRING_CVT"])
  n138(["SUBSTRING"])
  n148(["TEXT"])
  n160["Wide* (8)"]
  n161["WideStringCvt"]
  n162["WideText"]
  n2 --> n1
  n21 --> n20
  n30 --> n21
  n108 --> n1
  n110 --> n21
  n136 --> n21
  n148 --> n110
  n148 --> n136
  n148 --> n138
  n160 --> n110
  n160 --> n136
  n160 --> n138
  n161 --> n137
  n161 --> n160
  n162 --> n160
```

It also needs Numbers (1), Lists and options (1), Sequences (6).

## Lists and options

```mermaid
flowchart TD
  n3["Option"]
  n4["List"]
  n5["ListPair"]
  n119(["LIST"])
  n120(["LIST_PAIR"])
  n125(["OPTION"])
```

## Numbers

```mermaid
flowchart TD
  n6["IntInf<br>LargeInt"]
  n7["Int"]
  n8["Word"]
  n9["Word64<br>LargeWord"]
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
  n115(["IEEE_REAL"])
  n117(["INT_INF"])
  n121(["MATH"])
  n130(["PACK_REAL"])
  n131(["PACK_WORD"])
  n146(["REAL"])
  n157["Real32"]
  n158["PackReal32Big<br>PackReal32Little"]
  n7 --> n6
  n8 --> n7
  n9 --> n8
  n10 --> n9
  n11 --> n10
  n12 --> n7
  n13 --> n12
  n14 --> n12
  n15 --> n12
  n16 --> n7
  n17 --> n10
  n18 --> n10
  n19 --> n10
  n23 --> n22
  n23 --> n7
  n36 --> n23
  n36 --> n35
  n60 --> n12
  n60 --> n16
  n117 --> n12
  n117 --> n8
  n146 --> n23
  n146 --> n121
  n157 --> n146
  n157 --> n8
  n158 --> n157
  n158 --> n35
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
  n104(["ARRAY"])
  n105(["ARRAY_SLICE"])
  n142(["VECTOR"])
  n143(["VECTOR_SLICE"])
  n159["Real32* (5)"]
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
  n104 --> n24
  n105 --> n25
  n105 --> n26
  n143 --> n24
  n159 --> n28
  n159 --> n41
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
  n107(["BIT_FLAGS"])
  n111(["COMMAND_LINE"])
  n112(["DATE"])
  n114(["GENERIC_SOCK"])
  n116(["INET_SOCK"])
  n122(["NET_HOST_DB"])
  n123(["NET_PROT_DB"])
  n124(["NET_SERV_DB"])
  n126(["OS_FILE_SYS"])
  n127(["OS_IO"])
  n128(["OS_PATH"])
  n129(["OS_PROCESS"])
  n132(["POSIX_PROC_ENV"])
  n133(["POSIX_SIGNAL"])
  n134(["POSIX_SYS_DB"])
  n140(["TIMER"])
  n141(["UNIX_SOCK"])
  n144(["POSIX_TTY"])
  n145(["POSIX_IO"])
  n147(["OS"])
  n150(["WINDOWS"])
  n151(["UNIX"])
  n152(["SOCKET"])
  n153(["POSIX_PROCESS"])
  n154(["POSIX_FILE_SYS"])
  n155(["POSIX_ERROR"])
  n156(["POSIX"])
  n62 --> n61
  n63 --> n62
  n64 --> n62
  n65 --> n62
  n77 --> n62
  n79 --> n78
  n79 --> n77
  n80 --> n77
  n81 --> n77
  n82 --> n147
  n82 --> n65
  n82 --> n71
  n83 --> n147
  n83 --> n65
  n83 --> n71
  n112 --> n62
  n114 --> n77
  n116 --> n78
  n116 --> n77
  n126 --> n62
  n127 --> n62
  n129 --> n62
  n132 --> n62
  n140 --> n62
  n141 --> n77
  n144 --> n107
  n145 --> n107
  n147 --> n126
  n147 --> n127
  n147 --> n128
  n147 --> n129
  n150 --> n107
  n150 --> n147
  n150 --> n65
  n151 --> n147
  n151 --> n65
  n152 --> n78
  n152 --> n147
  n152 --> n65
  n153 --> n107
  n153 --> n147
  n153 --> n65
  n154 --> n107
  n154 --> n147
  n154 --> n65
  n155 --> n147
  n155 --> n65
  n156 --> n155
  n156 --> n154
  n156 --> n145
  n156 --> n153
  n156 --> n132
  n156 --> n133
  n156 --> n134
  n156 --> n144
```

It also needs Numbers (10), Text and characters (4), Lists and options (2), Input and output (12), Sequences (2).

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
  n106(["BIN_IO"])
  n118(["IO"])
  n139(["TEXT_STREAM_IO"])
  n149(["TEXT_IO"])
  n163["WideTextPrimIO<br>WideTextIO"]
  n68 --> n118
  n68 --> n66
  n69 --> n118
  n69 --> n66
  n70 --> n118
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
  n106 --> n70
  n106 --> n72
  n139 --> n68
  n149 --> n139
  n163 --> n74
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
  n99["Compiler"]
  n100(["REPL"])
  n101["Repl"]
  n102(["DISPLAY"])
  n103["Display"]
  n89 --> n88
  n89 --> n87
  n95 --> n94
```

It also needs Input and output (2), Sequences (5), Text and characters (2), The language (3), The operating system (5), Numbers (6).

---

<sub>Generated by runedoc from the library's index; do not edit.</sub>
