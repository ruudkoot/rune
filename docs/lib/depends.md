# What depends on what

[Libraries](README.md)

In each area diagram, a square node is a library in that area (named as `rune --library NAME` takes it)
and a rounded node is a direct dependency in another area. A solid arrow points to a dependency
in the same area, and a dashed arrow points to a dependency in another area.

Every library other than `basis` implicitly depends on `basis`. An arrow that a path of other arrows already implies is left out, so that what
is left is the shape of the libraries rather than a wall of lines: the 1473 requirements between the 211 libraries become 491 arrows, leaving libraries with no other dependencies pointing directly to `basis`.

## The areas

How the areas rest on each other; each node shows an area and how many libraries it has, and
the number on an arrow is how many reduced cross-area dependencies lead from the one to the other.

```mermaid
flowchart LR
  a0["The Basis Library<br>(1)"]
  a1["Data structures, binary, and I/O<br>(6)"]
  a2["Testing<br>(5)"]
  a3["Text and terminals<br>(8)"]
  a4["Data formats<br>(18)"]
  a5["XML and Web<br>(22)"]
  a6["Networking and protocols<br>(12)"]
  a7["Cryptography and digests<br>(3)"]
  a8["Compression and archives<br>(7)"]
  a9["Audio and MIDI<br>(6)"]
  a10["Graphics<br>(26)"]
  a11["Geospatial and GIS<br>(7)"]
  a12["Databases<br>(4)"]
  a13["Mathematics, time, and finance<br>(36)"]
  a14["Logic and solvers<br>(4)"]
  a15["Machine learning, NLP, and vision<br>(11)"]
  a16["Compiler and languages<br>(13)"]
  a17["Foreign interfaces<br>(9)"]
  a18["Science and engineering<br>(13)"]
  a9 -- 1 --> a7
  a9 -- 1 --> a4
  a9 -- 5 --> a1
  a9 -- 2 --> a13
  a9 -- 2 --> a3
  a9 -- 1 --> a5
  a16 -- 1 --> a8
  a16 -- 1 --> a7
  a16 -- 3 --> a4
  a16 -- 10 --> a1
  a16 -- 4 --> a14
  a16 -- 3 --> a13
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
  a4 -- 7 --> a3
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
  a11 -- 1 --> a1
  a11 -- 1 --> a12
  a11 -- 3 --> a10
  a11 -- 2 --> a13
  a11 -- 1 --> a6
  a11 -- 1 --> a5
  a10 -- 4 --> a8
  a10 -- 1 --> a7
  a10 -- 3 --> a4
  a10 -- 11 --> a1
  a10 -- 6 --> a13
  a10 -- 1 --> a18
  a10 -- 3 --> a3
  a10 -- 1 --> a0
  a10 -- 4 --> a5
  a14 -- 1 --> a7
  a14 -- 1 --> a4
  a14 -- 3 --> a1
  a14 -- 2 --> a13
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
  a13 -- 8 --> a1
  a13 -- 2 --> a12
  a13 -- 7 --> a10
  a13 -- 2 --> a14
  a13 -- 2 --> a2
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
  a18 -- 9 --> a13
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
  n37["graphio"]
  n1(["collections"])
  n4(["source"])
  n5(["io"])
  n13(["encoding"])
  n14(["entities"])
  n15(["pretty"])
  n40(["regex"])
  n42(["xml"])
  n54(["mathml"])
  n57(["xmldsig"])
  n58(["rdf"])
  n77(["zip"])
  n88(["color"])
  n89(["geom2d"])
  n90(["geom3d"])
  n91(["svg"])
  n95(["image"])
  n128(["math/stats"])
  n129(["graph"])
  n155(["calendar"])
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
  n37 --> n20
  n37 --> n26
  n20 -.-> n1
  n20 -.-> n15
  n20 -.-> n4
  n20 -.-> n5
  n21 -.-> n40
  n22 -.-> n13
  n22 -.-> n155
  n23 -.-> n155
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
  n28 -.-> n155
  n29 -.-> n42
  n31 -.-> n155
  n31 -.-> n128
  n32 -.-> n77
  n32 -.-> n57
  n33 -.-> n89
  n33 -.-> n95
  n33 -.-> n54
  n34 -.-> n77
  n34 -.-> n57
  n34 -.-> n58
  n35 -.-> n91
  n35 -.-> n90
  n35 -.-> n95
  n35 -.-> n54
  n36 -.-> n14
  n36 -.-> n4
  n36 -.-> n88
  n36 -.-> n129
  n37 -.-> n42
  n37 -.-> n129
```

## XML and Web

```mermaid
flowchart TD
  n38["idna"]
  n39["uri"]
  n40["regex"]
  n41["sgml"]
  n42["xml"]
  n43["xlink"]
  n44["xinclude"]
  n45["xdm"]
  n46["xpath"]
  n47["xsd"]
  n48["relaxng"]
  n49["xquery"]
  n50["xslt"]
  n51["xproc"]
  n52["css"]
  n53["html"]
  n54["mathml"]
  n55["mathml/draw"]
  n56["mathml/eval"]
  n57["xmldsig"]
  n58["rdf"]
  n59["rdf/http"]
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
  n60(["net/addr"])
  n65(["http"])
  n72(["digest"])
  n74(["pki"])
  n88(["color"])
  n92(["svg/draw"])
  n127(["math/float"])
  n131(["math/realinf"])
  n155(["calendar"])
  n39 --> n38
  n41 --> n42
  n42 --> n39
  n42 --> n52
  n43 --> n42
  n44 --> n42
  n45 --> n42
  n46 --> n40
  n46 --> n45
  n47 --> n46
  n48 --> n47
  n49 --> n47
  n50 --> n47
  n51 --> n44
  n51 --> n48
  n51 --> n49
  n51 --> n50
  n53 --> n42
  n54 --> n48
  n55 --> n54
  n56 --> n54
  n57 --> n42
  n58 --> n47
  n59 --> n58
  n38 -.-> n12
  n39 -.-> n60
  n40 -.-> n1
  n40 -.-> n12
  n42 -.-> n13
  n42 -.-> n14
  n46 -.-> n7
  n46 -.-> n20
  n51 -.-> n72
  n52 -.-> n15
  n52 -.-> n88
  n52 -.-> n4
  n52 -.-> n5
  n55 -.-> n92
  n56 -.-> n127
  n56 -.-> n131
  n57 -.-> n74
  n58 -.-> n72
  n58 -.-> n155
  n58 -.-> n26
  n59 -.-> n65
```

## Networking and protocols

```mermaid
flowchart TD
  n60["net/addr"]
  n61["net"]
  n62["net/sim"]
  n63["tls"]
  n64["quic"]
  n65["http"]
  n66["zmtp"]
  n67["jsonrpc"]
  n68["lsp"]
  n69["dap"]
  n70["jupyter"]
  n71["midi/net"]
  n0(["basis"])
  n1(["collections"])
  n2(["binary"])
  n7(["random"])
  n20(["json"])
  n39(["uri"])
  n73(["crypto"])
  n74(["pki"])
  n75(["compress"])
  n87(["midi"])
  n61 --> n60
  n62 --> n61
  n63 --> n61
  n64 --> n63
  n65 --> n64
  n66 --> n61
  n68 --> n67
  n69 --> n67
  n70 --> n66
  n71 --> n61
  n60 -.-> n0
  n61 -.-> n1
  n62 -.-> n7
  n63 -.-> n74
  n65 -.-> n20
  n65 -.-> n75
  n66 -.-> n2
  n67 -.-> n20
  n68 -.-> n39
  n70 -.-> n20
  n70 -.-> n73
  n71 -.-> n87
```

## Cryptography and digests

```mermaid
flowchart TD
  n72["digest"]
  n73["crypto"]
  n74["pki"]
  n0(["basis"])
  n2(["binary"])
  n28(["asn1"])
  n39(["uri"])
  n73 --> n72
  n74 --> n73
  n72 -.-> n0
  n73 -.-> n2
  n74 -.-> n39
  n74 -.-> n28
```

## Compression and archives

```mermaid
flowchart TD
  n75["compress"]
  n76["archive"]
  n77["zip"]
  n78["arj"]
  n79["lha"]
  n80["7z"]
  n81["tar"]
  n1(["collections"])
  n2(["binary"])
  n3(["checksum"])
  n7(["random"])
  n13(["encoding"])
  n15(["pretty"])
  n72(["digest"])
  n73(["crypto"])
  n155(["calendar"])
  n77 --> n75
  n77 --> n76
  n78 --> n75
  n78 --> n76
  n79 --> n75
  n79 --> n76
  n80 --> n75
  n80 --> n76
  n81 --> n75
  n81 --> n76
  n75 -.-> n2
  n75 -.-> n1
  n75 -.-> n72
  n75 -.-> n3
  n76 -.-> n155
  n76 -.-> n15
  n77 -.-> n13
  n77 -.-> n7
  n77 -.-> n73
  n78 -.-> n13
  n79 -.-> n13
  n80 -.-> n13
  n80 -.-> n7
  n80 -.-> n73
```

## Audio and MIDI

```mermaid
flowchart TD
  n82["riff"]
  n83["ogg"]
  n84["audio"]
  n85["wav"]
  n86["flac"]
  n87["midi"]
  n2(["binary"])
  n3(["checksum"])
  n5(["io"])
  n12(["unicode"])
  n13(["encoding"])
  n20(["json"])
  n42(["xml"])
  n72(["digest"])
  n127(["math/float"])
  n130(["rational"])
  n85 --> n82
  n85 --> n84
  n86 --> n83
  n86 --> n84
  n87 --> n82
  n82 -.-> n2
  n82 -.-> n13
  n83 -.-> n2
  n83 -.-> n12
  n83 -.-> n3
  n84 -.-> n127
  n85 -.-> n5
  n86 -.-> n5
  n86 -.-> n72
  n87 -.-> n20
  n87 -.-> n42
  n87 -.-> n130
```

## Graphics

```mermaid
flowchart TD
  n88["color"]
  n89["geom2d"]
  n90["geom3d"]
  n91["svg"]
  n92["svg/draw"]
  n93["icc"]
  n94["exif"]
  n95["image"]
  n96["png"]
  n97["jpeg"]
  n98["tiff"]
  n99["opentype"]
  n100["font"]
  n101["draw"]
  n102["pdf"]
  n103["pdf/draw"]
  n104["pdf/xmp"]
  n105["viz"]
  n106["plot"]
  n107["graphviz"]
  n108["dot/viz"]
  n109["graphio/viz"]
  n110["chem/draw"]
  n111["mesh"]
  n112["mesh/io"]
  n113["mesh/draw"]
  n0(["basis"])
  n1(["collections"])
  n2(["binary"])
  n3(["checksum"])
  n4(["source"])
  n5(["io"])
  n12(["unicode"])
  n13(["encoding"])
  n20(["json"])
  n36(["dot"])
  n37(["graphio"])
  n42(["xml"])
  n43(["xlink"])
  n58(["rdf"])
  n72(["digest"])
  n75(["compress"])
  n77(["zip"])
  n127(["math/float"])
  n128(["math/stats"])
  n129(["graph"])
  n155(["calendar"])
  n201(["chem"])
  n90 --> n89
  n91 --> n89
  n92 --> n96
  n92 --> n101
  n92 --> n91
  n93 --> n88
  n95 --> n93
  n96 --> n94
  n96 --> n95
  n97 --> n94
  n97 --> n95
  n98 --> n97
  n99 --> n89
  n100 --> n99
  n100 --> n95
  n101 --> n90
  n101 --> n100
  n102 --> n98
  n102 --> n99
  n103 --> n101
  n103 --> n102
  n104 --> n102
  n105 --> n101
  n106 --> n105
  n107 --> n105
  n108 --> n107
  n109 --> n107
  n110 --> n92
  n110 --> n105
  n111 --> n90
  n112 --> n96
  n112 --> n97
  n112 --> n111
  n113 --> n105
  n113 --> n111
  n88 -.-> n12
  n88 -.-> n1
  n89 -.-> n0
  n91 -.-> n75
  n91 -.-> n43
  n93 -.-> n2
  n93 -.-> n72
  n93 -.-> n13
  n94 -.-> n2
  n94 -.-> n1
  n96 -.-> n75
  n96 -.-> n5
  n97 -.-> n5
  n98 -.-> n75
  n99 -.-> n2
  n99 -.-> n1
  n99 -.-> n13
  n100 -.-> n3
  n100 -.-> n5
  n102 -.-> n42
  n104 -.-> n58
  n106 -.-> n128
  n106 -.-> n155
  n107 -.-> n127
  n107 -.-> n129
  n108 -.-> n36
  n109 -.-> n37
  n110 -.-> n201
  n111 -.-> n127
  n111 -.-> n129
  n111 -.-> n4
  n112 -.-> n77
  n112 -.-> n20
  n112 -.-> n42
```

## Geospatial and GIS

```mermaid
flowchart TD
  n114["gis"]
  n115["gis/io"]
  n116["gis/sqlite"]
  n117["gis/raster"]
  n118["gis/viz"]
  n119["gis/geoip"]
  n120["gis/network"]
  n5(["io"])
  n20(["json"])
  n42(["xml"])
  n60(["net/addr"])
  n77(["zip"])
  n89(["geom2d"])
  n98(["tiff"])
  n105(["viz"])
  n121(["sqlite"])
  n127(["math/float"])
  n129(["graph"])
  n115 --> n114
  n116 --> n114
  n117 --> n114
  n118 --> n114
  n119 --> n114
  n120 --> n115
  n114 -.-> n89
  n114 -.-> n127
  n115 -.-> n20
  n115 -.-> n42
  n115 -.-> n77
  n116 -.-> n121
  n117 -.-> n98
  n118 -.-> n105
  n119 -.-> n60
  n119 -.-> n5
  n120 -.-> n129
```

## Databases

```mermaid
flowchart TD
  n121["sqlite"]
  n122["rdf/sqlite"]
  n123["relation"]
  n124["cube"]
  n3(["checksum"])
  n7(["random"])
  n13(["encoding"])
  n20(["json"])
  n26(["csv"])
  n31(["formula"])
  n39(["uri"])
  n40(["regex"])
  n42(["xml"])
  n58(["rdf"])
  n155(["calendar"])
  n122 --> n121
  n123 --> n121
  n124 --> n123
  n121 -.-> n13
  n121 -.-> n20
  n121 -.-> n155
  n121 -.-> n7
  n121 -.-> n40
  n121 -.-> n39
  n122 -.-> n58
  n123 -.-> n26
  n123 -.-> n3
  n124 -.-> n42
  n124 -.-> n31
```

## Mathematics, time, and finance

```mermaid
flowchart TD
  n125["math/algebra"]
  n126["math/nt"]
  n127["math/float"]
  n128["math/stats"]
  n129["graph"]
  n130["rational"]
  n131["math/realinf"]
  n132["math/poly"]
  n133["math/padic"]
  n134["math/linalg"]
  n135["math/nf"]
  n136["math/csa"]
  n137["math/curve"]
  n138["math/modform"]
  n139["math/lfun"]
  n140["compat/pari"]
  n141["compat/pari/plot"]
  n142["tensor"]
  n143["tensor/io"]
  n144["tensor/image"]
  n145["tensor/audio"]
  n146["tensor/relation"]
  n147["tensor/realinf"]
  n148["sparse"]
  n149["sparse/io"]
  n150["sparse/plot"]
  n151["autograd"]
  n152["fft"]
  n153["fft/autograd"]
  n154["fft/plot"]
  n155["calendar"]
  n156["finance"]
  n157["stats"]
  n158["stats/relation"]
  n159["stats/io"]
  n160["stats/plot"]
  n0(["basis"])
  n1(["collections"])
  n2(["binary"])
  n3(["checksum"])
  n5(["io"])
  n7(["random"])
  n12(["unicode"])
  n15(["pretty"])
  n20(["json"])
  n72(["digest"])
  n75(["compress"])
  n77(["zip"])
  n84(["audio"])
  n92(["svg/draw"])
  n95(["image"])
  n103(["pdf/draw"])
  n106(["plot"])
  n123(["relation"])
  n163(["fd"])
  n164(["simplex"])
  n125 --> n130
  n126 --> n131
  n127 --> n142
  n128 --> n127
  n129 --> n148
  n131 --> n125
  n132 --> n126
  n133 --> n132
  n134 --> n132
  n135 --> n134
  n136 --> n135
  n137 --> n133
  n137 --> n135
  n138 --> n137
  n139 --> n138
  n140 --> n136
  n140 --> n139
  n141 --> n140
  n142 --> n130
  n143 --> n142
  n144 --> n142
  n146 --> n142
  n147 --> n142
  n147 --> n131
  n148 --> n142
  n149 --> n143
  n149 --> n148
  n150 --> n148
  n151 --> n127
  n152 --> n127
  n153 --> n151
  n153 --> n152
  n154 --> n152
  n155 --> n130
  n156 --> n128
  n156 --> n155
  n157 --> n148
  n157 --> n128
  n157 --> n151
  n158 --> n157
  n159 --> n143
  n159 --> n157
  n160 --> n157
  n125 -.-> n5
  n126 -.-> n7
  n129 -.-> n164
  n129 -.-> n163
  n130 -.-> n0
  n131 -.-> n1
  n137 -.-> n75
  n141 -.-> n106
  n141 -.-> n92
  n141 -.-> n103
  n142 -.-> n2
  n142 -.-> n1
  n142 -.-> n7
  n142 -.-> n15
  n143 -.-> n77
  n143 -.-> n20
  n144 -.-> n95
  n145 -.-> n84
  n146 -.-> n123
  n148 -.-> n5
  n150 -.-> n106
  n154 -.-> n106
  n155 -.-> n12
  n155 -.-> n1
  n155 -.-> n5
  n156 -.-> n72
  n156 -.-> n3
  n158 -.-> n123
  n160 -.-> n106
```

## Logic and solvers

```mermaid
flowchart TD
  n161["logic"]
  n162["bdd"]
  n163["fd"]
  n164["simplex"]
  n1(["collections"])
  n36(["dot"])
  n72(["digest"])
  n125(["math/algebra"])
  n130(["rational"])
  n161 --> n162
  n161 -.-> n72
  n161 -.-> n36
  n161 -.-> n125
  n162 -.-> n1
  n163 -.-> n1
  n164 -.-> n1
  n164 -.-> n130
```

## Machine learning, NLP, and vision

```mermaid
flowchart TD
  n165["nn"]
  n166["nn/onnx"]
  n167["nn/llm"]
  n168["ml"]
  n169["ml/io"]
  n170["ml/relation"]
  n171["ml/plot"]
  n202["nlp"]
  n203["nlp/speech"]
  n204["nlp/viz"]
  n205["nlp/rel"]
  n7(["random"])
  n13(["encoding"])
  n20(["json"])
  n40(["regex"])
  n42(["xml"])
  n75(["compress"])
  n84(["audio"])
  n91(["svg"])
  n105(["viz"])
  n106(["plot"])
  n123(["relation"])
  n128(["math/stats"])
  n143(["tensor/io"])
  n148(["sparse"])
  n151(["autograd"])
  n166 --> n165
  n167 --> n165
  n169 --> n168
  n170 --> n168
  n171 --> n168
  n203 --> n202
  n204 --> n203
  n205 --> n203
  n165 -.-> n143
  n165 -.-> n151
  n168 -.-> n148
  n168 -.-> n128
  n169 -.-> n42
  n169 -.-> n143
  n170 -.-> n123
  n171 -.-> n106
  n202 -.-> n13
  n202 -.-> n7
  n202 -.-> n40
  n202 -.-> n20
  n202 -.-> n75
  n203 -.-> n42
  n203 -.-> n84
  n203 -.-> n143
  n204 -.-> n91
  n204 -.-> n105
  n205 -.-> n123
```

## Compiler and languages

```mermaid
flowchart TD
  n172["compiler"]
  n173["binfmt"]
  n174["binfmt/obj"]
  n175["x64"]
  n176["aarch64"]
  n177["native"]
  n178["link"]
  n179["language/c"]
  n180["language/cpp"]
  n181["language/haskell"]
  n182["language/prolog"]
  n183["language/scheme"]
  n184["language/lisp"]
  n0(["basis"])
  n1(["collections"])
  n2(["binary"])
  n4(["source"])
  n5(["io"])
  n12(["unicode"])
  n20(["json"])
  n25(["sexpr"])
  n72(["digest"])
  n75(["compress"])
  n127(["math/float"])
  n130(["rational"])
  n162(["bdd"])
  n163(["fd"])
  n164(["simplex"])
  n174 --> n173
  n177 --> n175
  n177 --> n176
  n177 --> n173
  n178 --> n176
  n178 --> n173
  n180 --> n179
  n181 --> n180
  n172 -.-> n12
  n172 -.-> n1
  n173 -.-> n2
  n173 -.-> n12
  n173 -.-> n72
  n174 -.-> n75
  n174 -.-> n20
  n175 -.-> n2
  n176 -.-> n0
  n178 -.-> n1
  n179 -.-> n1
  n179 -.-> n5
  n179 -.-> n12
  n181 -.-> n4
  n181 -.-> n130
  n182 -.-> n2
  n182 -.-> n162
  n182 -.-> n164
  n182 -.-> n163
  n182 -.-> n4
  n183 -.-> n127
  n183 -.-> n25
  n184 -.-> n127
  n184 -.-> n162
  n184 -.-> n5
  n184 -.-> n25
```

## Foreign interfaces

```mermaid
flowchart TD
  n185["ffi/model"]
  n186["ffi/marshal"]
  n187["ffi/runtime"]
  n188["ffi/win32/common"]
  n189["ffi/win32/model"]
  n190["ffi/win32/mock"]
  n191["sdl"]
  n192["ffi/win32/sdldriver"]
  n193["ffi/win32/native"]
  n0(["basis"])
  n2(["binary"])
  n12(["unicode"])
  n20(["json"])
  n179(["language/c"])
  n187 --> n186
  n189 --> n188
  n190 --> n189
  n191 --> n187
  n192 --> n188
  n192 --> n191
  n193 --> n187
  n193 --> n188
  n185 -.-> n20
  n185 -.-> n179
  n186 -.-> n12
  n186 -.-> n2
  n188 -.-> n0
  n189 -.-> n12
```

## Science and engineering

```mermaid
flowchart TD
  n194["astro"]
  n195["astro/plot"]
  n196["astro/relation"]
  n197["bio"]
  n198["bio/viz"]
  n199["bio/graph"]
  n200["bio/rel"]
  n201["chem"]
  n206["units"]
  n207["units/tensor"]
  n208["units/realinf"]
  n209["units/relation"]
  n210["units/plot"]
  n4(["source"])
  n15(["pretty"])
  n20(["json"])
  n42(["xml"])
  n75(["compress"])
  n90(["geom3d"])
  n91(["svg"])
  n106(["plot"])
  n123(["relation"])
  n127(["math/float"])
  n128(["math/stats"])
  n129(["graph"])
  n131(["math/realinf"])
  n151(["autograd"])
  n152(["fft"])
  n155(["calendar"])
  n195 --> n194
  n196 --> n194
  n198 --> n197
  n199 --> n197
  n200 --> n197
  n207 --> n206
  n208 --> n206
  n209 --> n206
  n210 --> n206
  n194 -.-> n75
  n194 -.-> n20
  n194 -.-> n42
  n194 -.-> n155
  n194 -.-> n152
  n195 -.-> n106
  n196 -.-> n123
  n197 -.-> n75
  n197 -.-> n128
  n197 -.-> n20
  n197 -.-> n42
  n198 -.-> n91
  n198 -.-> n106
  n199 -.-> n129
  n200 -.-> n123
  n201 -.-> n127
  n201 -.-> n129
  n201 -.-> n90
  n201 -.-> n75
  n201 -.-> n20
  n201 -.-> n42
  n206 -.-> n15
  n206 -.-> n4
  n206 -.-> n155
  n207 -.-> n151
  n208 -.-> n131
  n209 -.-> n123
  n210 -.-> n106
```

---

<sub>Generated by runedoc; do not edit.</sub>
