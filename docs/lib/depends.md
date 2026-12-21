# What depends on what

[Libraries](README.md)

In each area diagram, a square node is a library in that area (named as `rune --library NAME` takes it)
and a rounded node is a direct dependency in another area. A solid arrow points to a dependency
in the same area, and a dashed arrow points to a dependency in another area.

Every library other than `basis` implicitly depends on `basis`. An arrow that a path of other arrows already implies is left out, so that what
is left is the shape of the libraries rather than a wall of lines: the 1020 requirements between the 149 libraries become 355 arrows, leaving libraries with no other dependencies pointing directly to `basis`.

## The areas

How the areas rest on each other; each node shows an area and how many libraries it has, and
the number on an arrow is how many reduced cross-area dependencies lead from the one to the other.

```mermaid
flowchart LR
  a0["The Basis Library<br>(1)"]
  a1["Data structures, binary, and I/O<br>(5)"]
  a2["Testing<br>(5)"]
  a3["Text and terminals<br>(7)"]
  a4["Data formats<br>(17)"]
  a5["XML and Web<br>(22)"]
  a6["Networking and protocols<br>(12)"]
  a7["Cryptography and digests<br>(3)"]
  a8["Compression and archives<br>(7)"]
  a9["Audio and MIDI<br>(6)"]
  a10["Graphics<br>(23)"]
  a11["Databases<br>(4)"]
  a12["Mathematics, time, and finance<br>(8)"]
  a13["Logic and solvers<br>(4)"]
  a14["Compiler and languages<br>(8)"]
  a15["Foreign interfaces<br>(9)"]
  a16["Science and engineering<br>(8)"]
  a9 -- 1 --> a7
  a9 -- 1 --> a4
  a9 -- 3 --> a1
  a9 -- 2 --> a12
  a9 -- 2 --> a3
  a9 -- 1 --> a5
  a14 -- 1 --> a8
  a14 -- 3 --> a4
  a14 -- 6 --> a1
  a14 -- 4 --> a13
  a14 -- 3 --> a12
  a14 -- 2 --> a3
  a8 -- 3 --> a7
  a8 -- 3 --> a1
  a8 -- 1 --> a12
  a8 -- 2 --> a2
  a8 -- 5 --> a3
  a7 -- 1 --> a4
  a7 -- 1 --> a1
  a7 -- 1 --> a0
  a7 -- 1 --> a5
  a4 -- 2 --> a8
  a4 -- 10 --> a1
  a4 -- 6 --> a10
  a4 -- 7 --> a12
  a4 -- 7 --> a3
  a4 -- 8 --> a5
  a1 -- 1 --> a3
  a1 -- 3 --> a0
  a11 -- 3 --> a4
  a11 -- 1 --> a1
  a11 -- 1 --> a12
  a11 -- 1 --> a2
  a11 -- 1 --> a3
  a11 -- 4 --> a5
  a15 -- 1 --> a14
  a15 -- 1 --> a4
  a15 -- 1 --> a1
  a15 -- 2 --> a3
  a15 -- 1 --> a0
  a10 -- 3 --> a8
  a10 -- 1 --> a7
  a10 -- 2 --> a4
  a10 -- 10 --> a1
  a10 -- 3 --> a12
  a10 -- 1 --> a16
  a10 -- 3 --> a3
  a10 -- 1 --> a0
  a10 -- 3 --> a5
  a13 -- 1 --> a7
  a13 -- 1 --> a4
  a13 -- 3 --> a1
  a13 -- 1 --> a12
  a12 -- 1 --> a9
  a12 -- 1 --> a8
  a12 -- 1 --> a7
  a12 -- 6 --> a1
  a12 -- 1 --> a11
  a12 -- 1 --> a10
  a12 -- 2 --> a13
  a12 -- 1 --> a2
  a12 -- 2 --> a3
  a12 -- 1 --> a0
  a6 -- 1 --> a9
  a6 -- 1 --> a8
  a6 -- 2 --> a7
  a6 -- 3 --> a4
  a6 -- 2 --> a1
  a6 -- 1 --> a2
  a6 -- 1 --> a0
  a6 -- 1 --> a5
  a16 -- 3 --> a8
  a16 -- 3 --> a4
  a16 -- 2 --> a11
  a16 -- 4 --> a10
  a16 -- 5 --> a12
  a16 -- 3 --> a5
  a2 -- 1 --> a4
  a2 -- 1 --> a1
  a2 -- 1 --> a3
  a2 -- 1 --> a0
  a3 -- 2 --> a4
  a3 -- 5 --> a1
  a3 -- 2 --> a0
  a5 -- 3 --> a7
  a5 -- 2 --> a4
  a5 -- 3 --> a1
  a5 -- 2 --> a10
  a5 -- 3 --> a12
  a5 -- 2 --> a6
  a5 -- 1 --> a2
  a5 -- 5 --> a3
```

## The Basis Library

```mermaid
flowchart TD
  n0["basis"]
```

## Data structures, binary, and I/O

```mermaid
flowchart TD
  n1["collections"]
  n2["binary"]
  n3["checksum"]
  n4["source"]
  n5["io"]
  n0(["basis"])
  n11(["unicode"])
  n5 --> n2
  n1 -.-> n0
  n2 -.-> n0
  n3 -.-> n0
  n4 -.-> n11
```

## Testing

```mermaid
flowchart TD
  n6["random"]
  n7["test/property"]
  n8["test/property/basis"]
  n9["test/unit"]
  n10["test/runner"]
  n0(["basis"])
  n1(["collections"])
  n17(["terminal"])
  n18(["json"])
  n7 --> n6
  n8 --> n7
  n9 --> n7
  n10 --> n9
  n6 -.-> n0
  n9 -.-> n1
  n10 -.-> n18
  n10 -.-> n17
```

## Text and terminals

```mermaid
flowchart TD
  n11["unicode"]
  n12["encoding"]
  n13["entities"]
  n14["pretty"]
  n15["markdown"]
  n16["markdown/frontmatter"]
  n17["terminal"]
  n0(["basis"])
  n1(["collections"])
  n4(["source"])
  n5(["io"])
  n20(["yaml"])
  n21(["toml"])
  n12 --> n11
  n14 --> n11
  n15 --> n14
  n15 --> n13
  n16 --> n15
  n17 --> n11
  n11 -.-> n0
  n13 -.-> n0
  n15 -.-> n1
  n15 -.-> n4
  n15 -.-> n5
  n16 -.-> n20
  n16 -.-> n21
  n17 -.-> n1
  n17 -.-> n5
```

## Data formats

```mermaid
flowchart TD
  n18["json"]
  n19["json/path"]
  n20["yaml"]
  n21["toml"]
  n22["ini"]
  n23["sexpr"]
  n24["csv"]
  n25["asn1"]
  n26["asn1/xer"]
  n27["asn1/jer"]
  n28["formula"]
  n29["opc"]
  n30["ooxml"]
  n31["odf/package"]
  n32["odf"]
  n33["dot"]
  n34["graphio"]
  n1(["collections"])
  n4(["source"])
  n5(["io"])
  n12(["encoding"])
  n13(["entities"])
  n14(["pretty"])
  n37(["regex"])
  n39(["xml"])
  n51(["mathml"])
  n54(["xmldsig"])
  n55(["rdf"])
  n74(["zip"])
  n85(["color"])
  n86(["geom2d"])
  n87(["geom3d"])
  n88(["svg"])
  n92(["image"])
  n112(["math"])
  n113(["graph"])
  n118(["calendar"])
  n19 --> n18
  n20 --> n18
  n21 --> n18
  n22 --> n18
  n26 --> n25
  n27 --> n18
  n27 --> n25
  n30 --> n29
  n30 --> n28
  n32 --> n28
  n32 --> n31
  n34 --> n18
  n34 --> n24
  n18 -.-> n1
  n18 -.-> n14
  n18 -.-> n4
  n18 -.-> n5
  n19 -.-> n37
  n20 -.-> n12
  n20 -.-> n118
  n21 -.-> n118
  n22 -.-> n12
  n23 -.-> n1
  n23 -.-> n4
  n23 -.-> n14
  n24 -.-> n1
  n24 -.-> n4
  n24 -.-> n5
  n25 -.-> n4
  n25 -.-> n12
  n25 -.-> n14
  n25 -.-> n118
  n26 -.-> n39
  n28 -.-> n118
  n28 -.-> n112
  n29 -.-> n74
  n29 -.-> n54
  n30 -.-> n86
  n30 -.-> n92
  n30 -.-> n51
  n31 -.-> n74
  n31 -.-> n54
  n31 -.-> n55
  n32 -.-> n88
  n32 -.-> n87
  n32 -.-> n92
  n32 -.-> n51
  n33 -.-> n13
  n33 -.-> n4
  n33 -.-> n85
  n33 -.-> n113
  n34 -.-> n39
  n34 -.-> n113
```

## XML and Web

```mermaid
flowchart TD
  n35["idna"]
  n36["uri"]
  n37["regex"]
  n38["sgml"]
  n39["xml"]
  n40["xlink"]
  n41["xinclude"]
  n42["xdm"]
  n43["xpath"]
  n44["xsd"]
  n45["relaxng"]
  n46["xquery"]
  n47["xslt"]
  n48["xproc"]
  n49["css"]
  n50["html"]
  n51["mathml"]
  n52["mathml/draw"]
  n53["mathml/eval"]
  n54["xmldsig"]
  n55["rdf"]
  n56["rdf/http"]
  n1(["collections"])
  n4(["source"])
  n5(["io"])
  n6(["random"])
  n11(["unicode"])
  n12(["encoding"])
  n13(["entities"])
  n14(["pretty"])
  n18(["json"])
  n24(["csv"])
  n57(["net/addr"])
  n62(["http"])
  n69(["digest"])
  n71(["pki"])
  n85(["color"])
  n89(["svg/draw"])
  n112(["math"])
  n115(["realinf"])
  n118(["calendar"])
  n36 --> n35
  n38 --> n39
  n39 --> n36
  n39 --> n49
  n40 --> n39
  n41 --> n39
  n42 --> n39
  n43 --> n37
  n43 --> n42
  n44 --> n43
  n45 --> n44
  n46 --> n44
  n47 --> n44
  n48 --> n41
  n48 --> n45
  n48 --> n46
  n48 --> n47
  n50 --> n39
  n51 --> n45
  n52 --> n51
  n53 --> n51
  n54 --> n39
  n55 --> n44
  n56 --> n55
  n35 -.-> n11
  n36 -.-> n57
  n37 -.-> n1
  n37 -.-> n11
  n39 -.-> n12
  n39 -.-> n13
  n43 -.-> n6
  n43 -.-> n18
  n48 -.-> n69
  n49 -.-> n14
  n49 -.-> n85
  n49 -.-> n4
  n49 -.-> n5
  n52 -.-> n89
  n53 -.-> n112
  n53 -.-> n115
  n54 -.-> n71
  n55 -.-> n69
  n55 -.-> n118
  n55 -.-> n24
  n56 -.-> n62
```

## Networking and protocols

```mermaid
flowchart TD
  n57["net/addr"]
  n58["net"]
  n59["net/sim"]
  n60["tls"]
  n61["quic"]
  n62["http"]
  n63["zmtp"]
  n64["jsonrpc"]
  n65["lsp"]
  n66["dap"]
  n67["jupyter"]
  n68["midi/net"]
  n0(["basis"])
  n1(["collections"])
  n2(["binary"])
  n6(["random"])
  n18(["json"])
  n36(["uri"])
  n70(["crypto"])
  n71(["pki"])
  n72(["compress"])
  n84(["midi"])
  n58 --> n57
  n59 --> n58
  n60 --> n58
  n61 --> n60
  n62 --> n61
  n63 --> n58
  n65 --> n64
  n66 --> n64
  n67 --> n63
  n68 --> n58
  n57 -.-> n0
  n58 -.-> n1
  n59 -.-> n6
  n60 -.-> n71
  n62 -.-> n18
  n62 -.-> n72
  n63 -.-> n2
  n64 -.-> n18
  n65 -.-> n36
  n67 -.-> n18
  n67 -.-> n70
  n68 -.-> n84
```

## Cryptography and digests

```mermaid
flowchart TD
  n69["digest"]
  n70["crypto"]
  n71["pki"]
  n0(["basis"])
  n2(["binary"])
  n25(["asn1"])
  n36(["uri"])
  n70 --> n69
  n71 --> n70
  n69 -.-> n0
  n70 -.-> n2
  n71 -.-> n36
  n71 -.-> n25
```

## Compression and archives

```mermaid
flowchart TD
  n72["compress"]
  n73["archive"]
  n74["zip"]
  n75["arj"]
  n76["lha"]
  n77["7z"]
  n78["tar"]
  n1(["collections"])
  n2(["binary"])
  n3(["checksum"])
  n6(["random"])
  n12(["encoding"])
  n14(["pretty"])
  n69(["digest"])
  n70(["crypto"])
  n118(["calendar"])
  n74 --> n72
  n74 --> n73
  n75 --> n72
  n75 --> n73
  n76 --> n72
  n76 --> n73
  n77 --> n72
  n77 --> n73
  n78 --> n72
  n78 --> n73
  n72 -.-> n2
  n72 -.-> n1
  n72 -.-> n69
  n72 -.-> n3
  n73 -.-> n118
  n73 -.-> n14
  n74 -.-> n12
  n74 -.-> n6
  n74 -.-> n70
  n75 -.-> n12
  n76 -.-> n12
  n77 -.-> n12
  n77 -.-> n6
  n77 -.-> n70
```

## Audio and MIDI

```mermaid
flowchart TD
  n79["riff"]
  n80["ogg"]
  n81["audio"]
  n82["wav"]
  n83["flac"]
  n84["midi"]
  n2(["binary"])
  n3(["checksum"])
  n11(["unicode"])
  n12(["encoding"])
  n18(["json"])
  n39(["xml"])
  n69(["digest"])
  n112(["math"])
  n114(["rational"])
  n82 --> n79
  n82 --> n81
  n83 --> n80
  n83 --> n81
  n84 --> n79
  n79 -.-> n2
  n79 -.-> n12
  n80 -.-> n2
  n80 -.-> n11
  n80 -.-> n3
  n81 -.-> n112
  n83 -.-> n69
  n84 -.-> n18
  n84 -.-> n39
  n84 -.-> n114
```

## Graphics

```mermaid
flowchart TD
  n85["color"]
  n86["geom2d"]
  n87["geom3d"]
  n88["svg"]
  n89["svg/draw"]
  n90["icc"]
  n91["exif"]
  n92["image"]
  n93["png"]
  n94["jpeg"]
  n95["tiff"]
  n96["opentype"]
  n97["font"]
  n98["draw"]
  n99["pdf"]
  n100["pdf/draw"]
  n101["pdf/xmp"]
  n102["viz"]
  n103["plot"]
  n104["graphviz"]
  n105["dot/viz"]
  n106["graphio/viz"]
  n107["chem/draw"]
  n0(["basis"])
  n1(["collections"])
  n2(["binary"])
  n3(["checksum"])
  n5(["io"])
  n11(["unicode"])
  n12(["encoding"])
  n33(["dot"])
  n34(["graphio"])
  n39(["xml"])
  n40(["xlink"])
  n55(["rdf"])
  n69(["digest"])
  n72(["compress"])
  n112(["math"])
  n113(["graph"])
  n118(["calendar"])
  n148(["chem"])
  n87 --> n86
  n88 --> n86
  n89 --> n93
  n89 --> n98
  n89 --> n88
  n90 --> n85
  n92 --> n90
  n93 --> n91
  n93 --> n92
  n94 --> n91
  n94 --> n92
  n95 --> n94
  n96 --> n86
  n97 --> n96
  n97 --> n92
  n98 --> n87
  n98 --> n97
  n99 --> n95
  n99 --> n96
  n100 --> n98
  n100 --> n99
  n101 --> n99
  n102 --> n98
  n103 --> n102
  n104 --> n102
  n105 --> n104
  n106 --> n104
  n107 --> n89
  n107 --> n102
  n85 -.-> n11
  n85 -.-> n1
  n86 -.-> n0
  n88 -.-> n72
  n88 -.-> n40
  n90 -.-> n2
  n90 -.-> n69
  n90 -.-> n12
  n91 -.-> n2
  n91 -.-> n1
  n93 -.-> n72
  n93 -.-> n5
  n94 -.-> n5
  n95 -.-> n72
  n96 -.-> n2
  n96 -.-> n1
  n96 -.-> n12
  n97 -.-> n3
  n97 -.-> n5
  n99 -.-> n39
  n101 -.-> n55
  n103 -.-> n112
  n103 -.-> n118
  n104 -.-> n113
  n105 -.-> n33
  n106 -.-> n34
  n107 -.-> n148
```

## Databases

```mermaid
flowchart TD
  n108["sqlite"]
  n109["rdf/sqlite"]
  n110["relation"]
  n111["cube"]
  n3(["checksum"])
  n6(["random"])
  n12(["encoding"])
  n18(["json"])
  n24(["csv"])
  n28(["formula"])
  n36(["uri"])
  n37(["regex"])
  n39(["xml"])
  n55(["rdf"])
  n118(["calendar"])
  n109 --> n108
  n110 --> n108
  n111 --> n110
  n108 -.-> n12
  n108 -.-> n18
  n108 -.-> n118
  n108 -.-> n6
  n108 -.-> n37
  n108 -.-> n36
  n109 -.-> n55
  n110 -.-> n24
  n110 -.-> n3
  n111 -.-> n39
  n111 -.-> n28
```

## Mathematics, time, and finance

```mermaid
flowchart TD
  n112["math"]
  n113["graph"]
  n114["rational"]
  n115["realinf"]
  n116["tensor"]
  n117["tensor/io"]
  n118["calendar"]
  n119["finance"]
  n0(["basis"])
  n1(["collections"])
  n3(["checksum"])
  n5(["io"])
  n6(["random"])
  n11(["unicode"])
  n14(["pretty"])
  n69(["digest"])
  n74(["zip"])
  n81(["audio"])
  n92(["image"])
  n110(["relation"])
  n122(["fd"])
  n123(["simplex"])
  n112 --> n116
  n113 --> n112
  n115 --> n114
  n116 --> n114
  n117 --> n115
  n118 --> n114
  n119 --> n112
  n119 --> n118
  n113 -.-> n123
  n113 -.-> n122
  n114 -.-> n0
  n115 -.-> n1
  n116 -.-> n1
  n116 -.-> n6
  n116 -.-> n14
  n116 -.-> n5
  n117 -.-> n74
  n117 -.-> n92
  n117 -.-> n81
  n117 -.-> n110
  n118 -.-> n11
  n118 -.-> n1
  n118 -.-> n5
  n119 -.-> n69
  n119 -.-> n3
```

## Logic and solvers

```mermaid
flowchart TD
  n120["logic"]
  n121["bdd"]
  n122["fd"]
  n123["simplex"]
  n1(["collections"])
  n33(["dot"])
  n69(["digest"])
  n114(["rational"])
  n120 --> n121
  n120 -.-> n69
  n120 -.-> n33
  n121 -.-> n1
  n122 -.-> n1
  n123 -.-> n1
  n123 -.-> n114
```

## Compiler and languages

```mermaid
flowchart TD
  n124["compiler"]
  n125["binfmt"]
  n126["language/c"]
  n127["language/cpp"]
  n128["language/haskell"]
  n129["language/prolog"]
  n130["language/scheme"]
  n131["language/lisp"]
  n1(["collections"])
  n2(["binary"])
  n4(["source"])
  n5(["io"])
  n11(["unicode"])
  n18(["json"])
  n23(["sexpr"])
  n72(["compress"])
  n112(["math"])
  n114(["rational"])
  n121(["bdd"])
  n122(["fd"])
  n123(["simplex"])
  n127 --> n126
  n128 --> n127
  n124 -.-> n11
  n124 -.-> n1
  n125 -.-> n72
  n125 -.-> n18
  n126 -.-> n1
  n126 -.-> n5
  n126 -.-> n11
  n128 -.-> n4
  n128 -.-> n114
  n129 -.-> n2
  n129 -.-> n121
  n129 -.-> n123
  n129 -.-> n122
  n129 -.-> n4
  n130 -.-> n112
  n130 -.-> n23
  n131 -.-> n112
  n131 -.-> n121
  n131 -.-> n23
```

## Foreign interfaces

```mermaid
flowchart TD
  n132["ffi/model"]
  n133["ffi/marshal"]
  n134["ffi/runtime"]
  n135["ffi/win32/common"]
  n136["ffi/win32/model"]
  n137["ffi/win32/mock"]
  n138["sdl"]
  n139["ffi/win32/sdldriver"]
  n140["ffi/win32/native"]
  n0(["basis"])
  n2(["binary"])
  n11(["unicode"])
  n18(["json"])
  n126(["language/c"])
  n134 --> n133
  n136 --> n135
  n137 --> n136
  n138 --> n134
  n139 --> n135
  n139 --> n138
  n140 --> n134
  n140 --> n135
  n132 -.-> n18
  n132 -.-> n126
  n133 -.-> n11
  n133 -.-> n2
  n135 -.-> n0
  n136 -.-> n11
```

## Science and engineering

```mermaid
flowchart TD
  n141["astro"]
  n142["astro/plot"]
  n143["astro/relation"]
  n144["bio"]
  n145["bio/viz"]
  n146["bio/graph"]
  n147["bio/rel"]
  n148["chem"]
  n18(["json"])
  n39(["xml"])
  n72(["compress"])
  n87(["geom3d"])
  n88(["svg"])
  n103(["plot"])
  n110(["relation"])
  n112(["math"])
  n113(["graph"])
  n118(["calendar"])
  n142 --> n141
  n143 --> n141
  n145 --> n144
  n146 --> n144
  n147 --> n144
  n141 -.-> n72
  n141 -.-> n18
  n141 -.-> n39
  n141 -.-> n118
  n141 -.-> n112
  n142 -.-> n103
  n143 -.-> n110
  n144 -.-> n72
  n144 -.-> n112
  n144 -.-> n18
  n144 -.-> n39
  n145 -.-> n88
  n145 -.-> n103
  n146 -.-> n113
  n147 -.-> n110
  n148 -.-> n113
  n148 -.-> n87
  n148 -.-> n72
  n148 -.-> n18
  n148 -.-> n39
```

---

<sub>Generated by runedoc; do not edit.</sub>
