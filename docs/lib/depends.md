# What depends on what

[Libraries](README.md)

In each area diagram, a square node is a library in that area (named as `rune --library NAME` takes it)
and a rounded node is a direct dependency in another area. A solid arrow points to a dependency
in the same area, and a dashed arrow points to a dependency in another area.

Every library other than `basis` implicitly depends on `basis`. An arrow that a path of other arrows already implies is left out, so that what
is left is the shape of the libraries rather than a wall of lines: the 1512 requirements between the 217 libraries become 516 arrows, leaving libraries with no other dependencies pointing directly to `basis`.

## The areas

How the areas rest on each other; each node shows an area and how many libraries it has, and
the number on an arrow is how many reduced cross-area dependencies lead from the one to the other.

```mermaid
flowchart LR
  a0["The Basis Library<br>(1)"]
  a1["Data structures, binary, and I/O<br>(6)"]
  a2["Testing<br>(5)"]
  a3["Text and terminals<br>(8)"]
  a4["Data formats<br>(19)"]
  a5["XML and Web<br>(22)"]
  a6["Networking and protocols<br>(12)"]
  a7["Cryptography and digests<br>(3)"]
  a8["Compression and archives<br>(7)"]
  a9["Audio and MIDI<br>(6)"]
  a10["Graphics<br>(28)"]
  a11["Geospatial and GIS<br>(7)"]
  a12["Databases<br>(4)"]
  a13["Mathematics, time, and finance<br>(39)"]
  a14["Logic and solvers<br>(4)"]
  a15["Machine learning, NLP, and vision<br>(11)"]
  a16["Compiler and languages<br>(13)"]
  a17["Foreign interfaces<br>(9)"]
  a18["Science and engineering<br>(13)"]
  a9 -- 1 --> a7
  a9 -- 1 --> a4
  a9 -- 6 --> a1
  a9 -- 2 --> a13
  a9 -- 1 --> a2
  a9 -- 2 --> a3
  a9 -- 1 --> a5
  a16 -- 1 --> a8
  a16 -- 1 --> a7
  a16 -- 3 --> a4
  a16 -- 11 --> a1
  a16 -- 4 --> a14
  a16 -- 3 --> a13
  a16 -- 1 --> a2
  a16 -- 3 --> a3
  a16 -- 1 --> a0
  a8 -- 3 --> a7
  a8 -- 3 --> a1
  a8 -- 1 --> a13
  a8 -- 2 --> a2
  a8 -- 5 --> a3
  a7 -- 1 --> a4
  a7 -- 1 --> a1
  a7 -- 1 --> a0
  a7 -- 1 --> a5
  a4 -- 2 --> a8
  a4 -- 11 --> a1
  a4 -- 6 --> a10
  a4 -- 7 --> a13
  a4 -- 8 --> a3
  a4 -- 8 --> a5
  a1 -- 2 --> a3
  a1 -- 3 --> a0
  a12 -- 3 --> a4
  a12 -- 1 --> a1
  a12 -- 1 --> a13
  a12 -- 1 --> a2
  a12 -- 1 --> a3
  a12 -- 4 --> a5
  a17 -- 1 --> a16
  a17 -- 1 --> a4
  a17 -- 1 --> a1
  a17 -- 2 --> a3
  a17 -- 1 --> a0
  a11 -- 1 --> a8
  a11 -- 1 --> a4
  a11 -- 2 --> a1
  a11 -- 1 --> a12
  a11 -- 3 --> a10
  a11 -- 2 --> a13
  a11 -- 1 --> a6
  a11 -- 1 --> a2
  a11 -- 1 --> a3
  a11 -- 1 --> a5
  a10 -- 4 --> a8
  a10 -- 1 --> a7
  a10 -- 3 --> a4
  a10 -- 11 --> a1
  a10 -- 7 --> a13
  a10 -- 1 --> a18
  a10 -- 1 --> a2
  a10 -- 4 --> a3
  a10 -- 1 --> a0
  a10 -- 4 --> a5
  a14 -- 1 --> a7
  a14 -- 1 --> a4
  a14 -- 4 --> a1
  a14 -- 1 --> a13
  a15 -- 1 --> a9
  a15 -- 1 --> a8
  a15 -- 1 --> a4
  a15 -- 2 --> a12
  a15 -- 3 --> a10
  a15 -- 6 --> a13
  a15 -- 1 --> a2
  a15 -- 1 --> a3
  a15 -- 3 --> a5
  a13 -- 1 --> a9
  a13 -- 2 --> a8
  a13 -- 1 --> a7
  a13 -- 1 --> a4
  a13 -- 9 --> a1
  a13 -- 2 --> a12
  a13 -- 7 --> a10
  a13 -- 2 --> a14
  a13 -- 4 --> a2
  a13 -- 2 --> a3
  a13 -- 1 --> a0
  a6 -- 1 --> a9
  a6 -- 1 --> a8
  a6 -- 2 --> a7
  a6 -- 3 --> a4
  a6 -- 2 --> a1
  a6 -- 1 --> a2
  a6 -- 1 --> a0
  a6 -- 1 --> a5
  a18 -- 3 --> a8
  a18 -- 3 --> a4
  a18 -- 1 --> a1
  a18 -- 3 --> a12
  a18 -- 5 --> a10
  a18 -- 10 --> a13
  a18 -- 1 --> a3
  a18 -- 3 --> a5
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
  a5 -- 3 --> a13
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
  n6["suffix"]
  n0(["basis"])
  n12(["unicode"])
  n5 --> n2
  n6 --> n1
  n1 -.-> n0
  n2 -.-> n0
  n3 -.-> n0
  n4 -.-> n12
  n6 -.-> n12
```

## Testing

```mermaid
flowchart TD
  n7["random"]
  n8["test/property"]
  n9["test/property/basis"]
  n10["test/unit"]
  n11["test/runner"]
  n0(["basis"])
  n1(["collections"])
  n19(["terminal"])
  n20(["json"])
  n8 --> n7
  n9 --> n8
  n10 --> n8
  n11 --> n10
  n7 -.-> n0
  n10 -.-> n1
  n11 -.-> n20
  n11 -.-> n19
```

## Text and terminals

```mermaid
flowchart TD
  n12["unicode"]
  n13["encoding"]
  n14["entities"]
  n15["pretty"]
  n16["pretty/repl"]
  n17["markdown"]
  n18["markdown/frontmatter"]
  n19["terminal"]
  n0(["basis"])
  n1(["collections"])
  n4(["source"])
  n5(["io"])
  n22(["yaml"])
  n23(["toml"])
  n13 --> n12
  n15 --> n12
  n16 --> n15
  n17 --> n15
  n17 --> n14
  n18 --> n17
  n19 --> n12
  n12 -.-> n0
  n14 -.-> n0
  n17 -.-> n1
  n17 -.-> n4
  n17 -.-> n5
  n18 -.-> n22
  n18 -.-> n23
  n19 -.-> n1
  n19 -.-> n5
```

## Data formats

```mermaid
flowchart TD
  n20["json"]
  n21["json/path"]
  n22["yaml"]
  n23["toml"]
  n24["ini"]
  n25["sexpr"]
  n26["csv"]
  n27["protobuf"]
  n28["asn1"]
  n29["asn1/xer"]
  n30["asn1/jer"]
  n31["formula"]
  n32["opc"]
  n33["ooxml"]
  n34["odf/package"]
  n35["odf"]
  n36["dot"]
  n37["dot/graph"]
  n38["graphio"]
  n1(["collections"])
  n4(["source"])
  n5(["io"])
  n13(["encoding"])
  n14(["entities"])
  n15(["pretty"])
  n41(["regex"])
  n43(["xml"])
  n55(["mathml"])
  n58(["xmldsig"])
  n59(["rdf"])
  n78(["zip"])
  n89(["color"])
  n90(["geom2d"])
  n91(["geom3d"])
  n92(["svg"])
  n96(["image"])
  n132(["graph"])
  n160(["calendar"])
  n162(["stats/core"])
  n21 --> n20
  n22 --> n20
  n23 --> n20
  n24 --> n20
  n29 --> n28
  n30 --> n20
  n30 --> n28
  n33 --> n32
  n33 --> n31
  n35 --> n31
  n35 --> n34
  n37 --> n36
  n38 --> n20
  n38 --> n26
  n20 -.-> n1
  n20 -.-> n15
  n20 -.-> n4
  n20 -.-> n5
  n21 -.-> n41
  n22 -.-> n13
  n22 -.-> n160
  n23 -.-> n160
  n24 -.-> n13
  n25 -.-> n1
  n25 -.-> n4
  n25 -.-> n15
  n26 -.-> n1
  n26 -.-> n4
  n26 -.-> n5
  n27 -.-> n5
  n28 -.-> n4
  n28 -.-> n13
  n28 -.-> n15
  n28 -.-> n160
  n29 -.-> n43
  n31 -.-> n160
  n31 -.-> n162
  n32 -.-> n78
  n32 -.-> n58
  n33 -.-> n90
  n33 -.-> n96
  n33 -.-> n55
  n34 -.-> n78
  n34 -.-> n58
  n34 -.-> n59
  n35 -.-> n92
  n35 -.-> n91
  n35 -.-> n96
  n35 -.-> n55
  n36 -.-> n14
  n36 -.-> n4
  n36 -.-> n15
  n36 -.-> n89
  n37 -.-> n132
  n38 -.-> n43
  n38 -.-> n132
```

## XML and Web

```mermaid
flowchart TD
  n39["idna"]
  n40["uri"]
  n41["regex"]
  n42["sgml"]
  n43["xml"]
  n44["xlink"]
  n45["xinclude"]
  n46["xdm"]
  n47["xpath"]
  n48["xsd"]
  n49["relaxng"]
  n50["xquery"]
  n51["xslt"]
  n52["xproc"]
  n53["css"]
  n54["html"]
  n55["mathml"]
  n56["mathml/draw"]
  n57["mathml/eval"]
  n58["xmldsig"]
  n59["rdf"]
  n60["rdf/http"]
  n1(["collections"])
  n4(["source"])
  n5(["io"])
  n7(["random"])
  n12(["unicode"])
  n13(["encoding"])
  n14(["entities"])
  n15(["pretty"])
  n20(["json"])
  n26(["csv"])
  n61(["net/addr"])
  n66(["http"])
  n73(["digest"])
  n75(["pki"])
  n89(["color"])
  n93(["svg/draw"])
  n131(["math/float"])
  n136(["math/realinf"])
  n160(["calendar"])
  n40 --> n39
  n42 --> n43
  n43 --> n40
  n43 --> n53
  n44 --> n43
  n45 --> n43
  n46 --> n43
  n47 --> n41
  n47 --> n46
  n48 --> n47
  n49 --> n48
  n50 --> n48
  n51 --> n48
  n52 --> n45
  n52 --> n49
  n52 --> n50
  n52 --> n51
  n54 --> n43
  n55 --> n49
  n56 --> n55
  n57 --> n55
  n58 --> n43
  n59 --> n48
  n60 --> n59
  n39 -.-> n12
  n40 -.-> n61
  n41 -.-> n1
  n41 -.-> n12
  n43 -.-> n13
  n43 -.-> n14
  n47 -.-> n7
  n47 -.-> n20
  n52 -.-> n73
  n53 -.-> n15
  n53 -.-> n89
  n53 -.-> n4
  n53 -.-> n5
  n56 -.-> n93
  n57 -.-> n131
  n57 -.-> n136
  n58 -.-> n75
  n59 -.-> n73
  n59 -.-> n160
  n59 -.-> n26
  n60 -.-> n66
```

## Networking and protocols

```mermaid
flowchart TD
  n61["net/addr"]
  n62["net"]
  n63["net/sim"]
  n64["tls"]
  n65["quic"]
  n66["http"]
  n67["zmtp"]
  n68["jsonrpc"]
  n69["lsp"]
  n70["dap"]
  n71["jupyter"]
  n72["midi/net"]
  n0(["basis"])
  n1(["collections"])
  n2(["binary"])
  n7(["random"])
  n20(["json"])
  n40(["uri"])
  n74(["crypto"])
  n75(["pki"])
  n76(["compress"])
  n88(["midi"])
  n62 --> n61
  n63 --> n62
  n64 --> n62
  n65 --> n64
  n66 --> n65
  n67 --> n62
  n69 --> n68
  n70 --> n68
  n71 --> n67
  n72 --> n62
  n61 -.-> n0
  n62 -.-> n1
  n63 -.-> n7
  n64 -.-> n75
  n66 -.-> n20
  n66 -.-> n76
  n67 -.-> n2
  n68 -.-> n20
  n69 -.-> n40
  n71 -.-> n20
  n71 -.-> n74
  n72 -.-> n88
```

## Cryptography and digests

```mermaid
flowchart TD
  n73["digest"]
  n74["crypto"]
  n75["pki"]
  n0(["basis"])
  n2(["binary"])
  n28(["asn1"])
  n40(["uri"])
  n74 --> n73
  n75 --> n74
  n73 -.-> n0
  n74 -.-> n2
  n75 -.-> n40
  n75 -.-> n28
```

## Compression and archives

```mermaid
flowchart TD
  n76["compress"]
  n77["archive"]
  n78["zip"]
  n79["arj"]
  n80["lha"]
  n81["7z"]
  n82["tar"]
  n1(["collections"])
  n2(["binary"])
  n3(["checksum"])
  n7(["random"])
  n13(["encoding"])
  n15(["pretty"])
  n73(["digest"])
  n74(["crypto"])
  n160(["calendar"])
  n78 --> n76
  n78 --> n77
  n79 --> n76
  n79 --> n77
  n80 --> n76
  n80 --> n77
  n81 --> n76
  n81 --> n77
  n82 --> n76
  n82 --> n77
  n76 -.-> n2
  n76 -.-> n1
  n76 -.-> n73
  n76 -.-> n3
  n77 -.-> n160
  n77 -.-> n15
  n78 -.-> n13
  n78 -.-> n7
  n78 -.-> n74
  n79 -.-> n13
  n80 -.-> n13
  n81 -.-> n13
  n81 -.-> n7
  n81 -.-> n74
```

## Audio and MIDI

```mermaid
flowchart TD
  n83["riff"]
  n84["ogg"]
  n85["audio"]
  n86["wav"]
  n87["flac"]
  n88["midi"]
  n2(["binary"])
  n3(["checksum"])
  n5(["io"])
  n7(["random"])
  n12(["unicode"])
  n13(["encoding"])
  n20(["json"])
  n43(["xml"])
  n73(["digest"])
  n131(["math/float"])
  n135(["rational"])
  n86 --> n83
  n86 --> n85
  n87 --> n84
  n87 --> n85
  n88 --> n83
  n83 -.-> n2
  n83 -.-> n13
  n84 -.-> n2
  n84 -.-> n12
  n84 -.-> n3
  n85 -.-> n2
  n85 -.-> n7
  n85 -.-> n131
  n86 -.-> n5
  n87 -.-> n5
  n87 -.-> n73
  n88 -.-> n20
  n88 -.-> n43
  n88 -.-> n135
```

## Graphics

```mermaid
flowchart TD
  n89["color"]
  n90["geom2d"]
  n91["geom3d"]
  n92["svg"]
  n93["svg/draw"]
  n94["icc"]
  n95["exif"]
  n96["image"]
  n97["png"]
  n98["jpeg"]
  n99["tiff"]
  n100["opentype"]
  n101["font"]
  n102["draw"]
  n103["pdf"]
  n104["pdf/draw"]
  n105["pdf/xmp"]
  n106["viz"]
  n107["plot"]
  n108["graphviz"]
  n109["dot/viz"]
  n110["graphio/viz"]
  n111["chem/draw"]
  n112["mesh"]
  n113["mesh/csg"]
  n114["mesh/geom"]
  n115["mesh/io"]
  n116["mesh/draw"]
  n0(["basis"])
  n1(["collections"])
  n2(["binary"])
  n3(["checksum"])
  n5(["io"])
  n7(["random"])
  n12(["unicode"])
  n13(["encoding"])
  n16(["pretty/repl"])
  n20(["json"])
  n37(["dot/graph"])
  n38(["graphio"])
  n43(["xml"])
  n44(["xlink"])
  n59(["rdf"])
  n73(["digest"])
  n76(["compress"])
  n78(["zip"])
  n132(["graph"])
  n135(["rational"])
  n153(["sparse"])
  n160(["calendar"])
  n162(["stats/core"])
  n207(["chem"])
  n91 --> n90
  n92 --> n90
  n93 --> n97
  n93 --> n102
  n93 --> n92
  n94 --> n89
  n96 --> n94
  n97 --> n95
  n97 --> n96
  n98 --> n95
  n98 --> n96
  n99 --> n98
  n100 --> n90
  n101 --> n100
  n101 --> n96
  n102 --> n91
  n102 --> n101
  n103 --> n99
  n103 --> n100
  n104 --> n102
  n104 --> n103
  n105 --> n103
  n106 --> n102
  n107 --> n106
  n108 --> n106
  n109 --> n108
  n110 --> n108
  n111 --> n93
  n111 --> n106
  n112 --> n91
  n113 --> n112
  n114 --> n112
  n115 --> n97
  n115 --> n98
  n115 --> n114
  n116 --> n106
  n116 --> n114
  n89 -.-> n12
  n89 -.-> n1
  n90 -.-> n0
  n92 -.-> n76
  n92 -.-> n44
  n94 -.-> n2
  n94 -.-> n73
  n94 -.-> n13
  n95 -.-> n2
  n95 -.-> n1
  n97 -.-> n76
  n97 -.-> n5
  n98 -.-> n5
  n99 -.-> n76
  n100 -.-> n2
  n100 -.-> n1
  n100 -.-> n13
  n101 -.-> n3
  n101 -.-> n5
  n103 -.-> n43
  n105 -.-> n59
  n107 -.-> n162
  n107 -.-> n160
  n108 -.-> n153
  n108 -.-> n132
  n109 -.-> n37
  n110 -.-> n38
  n111 -.-> n207
  n112 -.-> n1
  n112 -.-> n7
  n113 -.-> n135
  n114 -.-> n16
  n114 -.-> n153
  n114 -.-> n132
  n115 -.-> n78
  n115 -.-> n20
  n115 -.-> n43
```

## Geospatial and GIS

```mermaid
flowchart TD
  n117["gis"]
  n118["gis/io"]
  n119["gis/sqlite"]
  n120["gis/raster"]
  n121["gis/viz"]
  n122["gis/geoip"]
  n123["gis/network"]
  n2(["binary"])
  n5(["io"])
  n7(["random"])
  n15(["pretty"])
  n20(["json"])
  n43(["xml"])
  n61(["net/addr"])
  n78(["zip"])
  n90(["geom2d"])
  n99(["tiff"])
  n106(["viz"])
  n124(["sqlite"])
  n131(["math/float"])
  n132(["graph"])
  n118 --> n117
  n119 --> n117
  n120 --> n117
  n121 --> n117
  n122 --> n117
  n123 --> n118
  n117 -.-> n2
  n117 -.-> n15
  n117 -.-> n90
  n117 -.-> n131
  n118 -.-> n20
  n118 -.-> n43
  n118 -.-> n78
  n119 -.-> n124
  n120 -.-> n99
  n121 -.-> n7
  n121 -.-> n106
  n122 -.-> n61
  n122 -.-> n5
  n123 -.-> n132
```

## Databases

```mermaid
flowchart TD
  n124["sqlite"]
  n125["rdf/sqlite"]
  n126["relation"]
  n127["cube"]
  n3(["checksum"])
  n7(["random"])
  n13(["encoding"])
  n20(["json"])
  n26(["csv"])
  n31(["formula"])
  n40(["uri"])
  n41(["regex"])
  n43(["xml"])
  n59(["rdf"])
  n160(["calendar"])
  n125 --> n124
  n126 --> n124
  n127 --> n126
  n124 -.-> n13
  n124 -.-> n20
  n124 -.-> n160
  n124 -.-> n7
  n124 -.-> n41
  n124 -.-> n40
  n125 -.-> n59
  n126 -.-> n26
  n126 -.-> n3
  n127 -.-> n43
  n127 -.-> n31
```

## Mathematics, time, and finance

```mermaid
flowchart TD
  n128["math/algebra"]
  n129["math/data"]
  n130["math/nt"]
  n131["math/float"]
  n132["graph"]
  n133["graph/exact"]
  n134["graph/sparse"]
  n135["rational"]
  n136["math/realinf"]
  n137["math/poly"]
  n138["math/padic"]
  n139["math/linalg"]
  n140["math/nf"]
  n141["math/csa"]
  n142["math/curve"]
  n143["math/modform"]
  n144["math/lfun"]
  n145["compat/pari"]
  n146["compat/pari/plot"]
  n147["tensor"]
  n148["tensor/io"]
  n149["tensor/image"]
  n150["tensor/audio"]
  n151["tensor/relation"]
  n152["tensor/realinf"]
  n153["sparse"]
  n154["sparse/io"]
  n155["sparse/plot"]
  n156["autograd"]
  n157["fft"]
  n158["fft/autograd"]
  n159["fft/plot"]
  n160["calendar"]
  n161["finance"]
  n162["stats/core"]
  n163["stats"]
  n164["stats/relation"]
  n165["stats/io"]
  n166["stats/plot"]
  n0(["basis"])
  n1(["collections"])
  n2(["binary"])
  n3(["checksum"])
  n5(["io"])
  n7(["random"])
  n12(["unicode"])
  n15(["pretty"])
  n20(["json"])
  n73(["digest"])
  n76(["compress"])
  n78(["zip"])
  n85(["audio"])
  n93(["svg/draw"])
  n96(["image"])
  n104(["pdf/draw"])
  n107(["plot"])
  n126(["relation"])
  n169(["fd"])
  n170(["simplex"])
  n128 --> n135
  n129 --> n128
  n130 --> n136
  n131 --> n128
  n133 --> n132
  n134 --> n132
  n134 --> n153
  n136 --> n128
  n137 --> n130
  n138 --> n137
  n139 --> n137
  n140 --> n139
  n141 --> n140
  n142 --> n138
  n142 --> n140
  n143 --> n142
  n144 --> n143
  n145 --> n129
  n145 --> n141
  n145 --> n144
  n146 --> n145
  n147 --> n131
  n148 --> n147
  n149 --> n147
  n150 --> n147
  n151 --> n147
  n152 --> n147
  n152 --> n136
  n153 --> n147
  n154 --> n148
  n154 --> n153
  n155 --> n153
  n156 --> n147
  n157 --> n147
  n157 --> n162
  n158 --> n156
  n158 --> n157
  n159 --> n157
  n160 --> n135
  n161 --> n162
  n161 --> n147
  n161 --> n160
  n162 --> n131
  n163 --> n153
  n163 --> n157
  n163 --> n156
  n164 --> n163
  n165 --> n148
  n165 --> n163
  n166 --> n163
  n129 -.-> n5
  n129 -.-> n76
  n130 -.-> n7
  n131 -.-> n1
  n132 -.-> n1
  n132 -.-> n7
  n133 -.-> n170
  n133 -.-> n169
  n135 -.-> n0
  n136 -.-> n1
  n146 -.-> n107
  n146 -.-> n93
  n146 -.-> n104
  n147 -.-> n2
  n147 -.-> n7
  n147 -.-> n15
  n148 -.-> n78
  n148 -.-> n20
  n149 -.-> n96
  n150 -.-> n85
  n151 -.-> n126
  n153 -.-> n5
  n155 -.-> n107
  n159 -.-> n107
  n160 -.-> n12
  n160 -.-> n1
  n160 -.-> n5
  n161 -.-> n73
  n161 -.-> n3
  n162 -.-> n7
  n164 -.-> n126
  n166 -.-> n107
```

## Logic and solvers

```mermaid
flowchart TD
  n167["logic"]
  n168["bdd"]
  n169["fd"]
  n170["simplex"]
  n1(["collections"])
  n2(["binary"])
  n36(["dot"])
  n73(["digest"])
  n135(["rational"])
  n167 --> n168
  n167 -.-> n2
  n167 -.-> n73
  n167 -.-> n36
  n168 -.-> n1
  n169 -.-> n1
  n170 -.-> n1
  n170 -.-> n135
```

## Machine learning, NLP, and vision

```mermaid
flowchart TD
  n171["nn"]
  n172["nn/onnx"]
  n173["nn/llm"]
  n174["ml"]
  n175["ml/io"]
  n176["ml/relation"]
  n177["ml/plot"]
  n208["nlp"]
  n209["nlp/speech"]
  n210["nlp/viz"]
  n211["nlp/rel"]
  n7(["random"])
  n13(["encoding"])
  n20(["json"])
  n41(["regex"])
  n43(["xml"])
  n76(["compress"])
  n85(["audio"])
  n92(["svg"])
  n106(["viz"])
  n107(["plot"])
  n126(["relation"])
  n148(["tensor/io"])
  n153(["sparse"])
  n156(["autograd"])
  n162(["stats/core"])
  n172 --> n171
  n173 --> n171
  n175 --> n174
  n176 --> n174
  n177 --> n174
  n209 --> n208
  n210 --> n209
  n211 --> n209
  n171 -.-> n148
  n171 -.-> n156
  n174 -.-> n153
  n174 -.-> n162
  n175 -.-> n43
  n175 -.-> n148
  n176 -.-> n126
  n177 -.-> n107
  n208 -.-> n13
  n208 -.-> n7
  n208 -.-> n41
  n208 -.-> n20
  n208 -.-> n76
  n209 -.-> n43
  n209 -.-> n85
  n209 -.-> n148
  n210 -.-> n92
  n210 -.-> n106
  n211 -.-> n126
```

## Compiler and languages

```mermaid
flowchart TD
  n178["compiler"]
  n179["binfmt"]
  n180["binfmt/obj"]
  n181["x64"]
  n182["aarch64"]
  n183["native"]
  n184["link"]
  n185["language/c"]
  n186["language/cpp"]
  n187["language/haskell"]
  n188["language/prolog"]
  n189["language/scheme"]
  n190["language/lisp"]
  n0(["basis"])
  n1(["collections"])
  n2(["binary"])
  n4(["source"])
  n5(["io"])
  n7(["random"])
  n12(["unicode"])
  n20(["json"])
  n25(["sexpr"])
  n73(["digest"])
  n76(["compress"])
  n131(["math/float"])
  n135(["rational"])
  n168(["bdd"])
  n169(["fd"])
  n170(["simplex"])
  n180 --> n179
  n183 --> n181
  n183 --> n182
  n183 --> n179
  n184 --> n182
  n184 --> n179
  n186 --> n185
  n187 --> n186
  n178 -.-> n12
  n178 -.-> n1
  n179 -.-> n2
  n179 -.-> n12
  n179 -.-> n73
  n180 -.-> n76
  n180 -.-> n20
  n181 -.-> n2
  n182 -.-> n0
  n184 -.-> n1
  n185 -.-> n1
  n185 -.-> n5
  n185 -.-> n12
  n187 -.-> n4
  n187 -.-> n135
  n188 -.-> n2
  n188 -.-> n168
  n188 -.-> n170
  n188 -.-> n169
  n188 -.-> n4
  n189 -.-> n2
  n189 -.-> n131
  n189 -.-> n25
  n190 -.-> n131
  n190 -.-> n168
  n190 -.-> n7
  n190 -.-> n5
  n190 -.-> n25
```

## Foreign interfaces

```mermaid
flowchart TD
  n191["ffi/model"]
  n192["ffi/marshal"]
  n193["ffi/runtime"]
  n194["ffi/win32/common"]
  n195["ffi/win32/model"]
  n196["ffi/win32/mock"]
  n197["sdl"]
  n198["ffi/win32/sdldriver"]
  n199["ffi/win32/native"]
  n0(["basis"])
  n2(["binary"])
  n12(["unicode"])
  n20(["json"])
  n185(["language/c"])
  n193 --> n192
  n195 --> n194
  n196 --> n195
  n197 --> n193
  n198 --> n194
  n198 --> n197
  n199 --> n193
  n199 --> n194
  n191 -.-> n20
  n191 -.-> n185
  n192 -.-> n12
  n192 -.-> n2
  n194 -.-> n0
  n195 -.-> n12
```

## Science and engineering

```mermaid
flowchart TD
  n200["astro"]
  n201["astro/plot"]
  n202["astro/relation"]
  n203["bio"]
  n204["bio/viz"]
  n205["bio/graph"]
  n206["bio/rel"]
  n207["chem"]
  n212["units"]
  n213["units/tensor"]
  n214["units/realinf"]
  n215["units/relation"]
  n216["units/plot"]
  n4(["source"])
  n15(["pretty"])
  n20(["json"])
  n43(["xml"])
  n76(["compress"])
  n91(["geom3d"])
  n92(["svg"])
  n107(["plot"])
  n126(["relation"])
  n132(["graph"])
  n136(["math/realinf"])
  n147(["tensor"])
  n156(["autograd"])
  n157(["fft"])
  n160(["calendar"])
  n162(["stats/core"])
  n201 --> n200
  n202 --> n200
  n204 --> n203
  n205 --> n203
  n206 --> n203
  n213 --> n212
  n214 --> n212
  n215 --> n212
  n216 --> n212
  n200 -.-> n76
  n200 -.-> n20
  n200 -.-> n43
  n200 -.-> n160
  n200 -.-> n157
  n201 -.-> n107
  n202 -.-> n126
  n203 -.-> n76
  n203 -.-> n162
  n203 -.-> n147
  n203 -.-> n20
  n203 -.-> n43
  n204 -.-> n92
  n204 -.-> n107
  n205 -.-> n132
  n206 -.-> n126
  n207 -.-> n147
  n207 -.-> n132
  n207 -.-> n91
  n207 -.-> n76
  n207 -.-> n20
  n207 -.-> n43
  n212 -.-> n15
  n212 -.-> n4
  n212 -.-> n160
  n213 -.-> n156
  n214 -.-> n136
  n215 -.-> n126
  n216 -.-> n107
```

---

<sub>Generated by runedoc; do not edit.</sub>
