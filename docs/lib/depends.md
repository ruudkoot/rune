# What depends on what

[Libraries](README.md)

In each area diagram, a square node is a library in that area (named as `rune --library NAME` takes it)
and a rounded node is a direct dependency in another area. A solid arrow points to a dependency
in the same area, and a dashed arrow points to a dependency in another area.

Every library other than `basis` implicitly depends on `basis`. An arrow that a path of other arrows already implies is left out, so that what
is left is the shape of the libraries rather than a wall of lines: the 1470 requirements between the 212 libraries become 483 arrows, leaving libraries with no other dependencies pointing directly to `basis`.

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
  a6["Concurrency<br>(8)"]
  a7["Networking and protocols<br>(12)"]
  a8["Cryptography and digests<br>(3)"]
  a9["Compression and archives<br>(7)"]
  a10["Audio and MIDI<br>(6)"]
  a11["Graphics<br>(26)"]
  a12["Geospatial and GIS<br>(7)"]
  a13["Databases<br>(4)"]
  a14["Mathematics, time, and finance<br>(32)"]
  a15["Logic and solvers<br>(4)"]
  a16["Machine learning, NLP, and vision<br>(11)"]
  a17["Compiler and languages<br>(13)"]
  a18["Foreign interfaces<br>(9)"]
  a19["Science and engineering<br>(13)"]
  a10 -- 1 --> a8
  a10 -- 1 --> a4
  a10 -- 3 --> a1
  a10 -- 2 --> a14
  a10 -- 2 --> a3
  a10 -- 1 --> a5
  a17 -- 1 --> a9
  a17 -- 1 --> a8
  a17 -- 3 --> a4
  a17 -- 9 --> a1
  a17 -- 4 --> a15
  a17 -- 3 --> a14
  a17 -- 3 --> a3
  a17 -- 1 --> a0
  a9 -- 3 --> a8
  a9 -- 3 --> a1
  a9 -- 1 --> a14
  a9 -- 2 --> a2
  a9 -- 5 --> a3
  a6 -- 2 --> a0
  a8 -- 1 --> a4
  a8 -- 1 --> a1
  a8 -- 1 --> a0
  a8 -- 1 --> a5
  a4 -- 2 --> a9
  a4 -- 10 --> a1
  a4 -- 6 --> a11
  a4 -- 7 --> a14
  a4 -- 7 --> a3
  a4 -- 8 --> a5
  a1 -- 1 --> a3
  a1 -- 3 --> a0
  a13 -- 3 --> a4
  a13 -- 1 --> a1
  a13 -- 1 --> a14
  a13 -- 1 --> a2
  a13 -- 1 --> a3
  a13 -- 4 --> a5
  a18 -- 1 --> a17
  a18 -- 1 --> a4
  a18 -- 1 --> a1
  a18 -- 2 --> a3
  a18 -- 1 --> a0
  a12 -- 1 --> a9
  a12 -- 1 --> a4
  a12 -- 1 --> a13
  a12 -- 3 --> a11
  a12 -- 2 --> a14
  a12 -- 1 --> a7
  a12 -- 1 --> a5
  a11 -- 4 --> a9
  a11 -- 1 --> a8
  a11 -- 3 --> a4
  a11 -- 11 --> a1
  a11 -- 6 --> a14
  a11 -- 1 --> a19
  a11 -- 3 --> a3
  a11 -- 1 --> a0
  a11 -- 4 --> a5
  a15 -- 1 --> a8
  a15 -- 1 --> a4
  a15 -- 3 --> a1
  a15 -- 2 --> a14
  a16 -- 1 --> a9
  a16 -- 1 --> a4
  a16 -- 1 --> a13
  a16 -- 3 --> a11
  a16 -- 6 --> a14
  a16 -- 1 --> a2
  a16 -- 1 --> a3
  a16 -- 3 --> a5
  a14 -- 1 --> a10
  a14 -- 3 --> a9
  a14 -- 1 --> a8
  a14 -- 7 --> a1
  a14 -- 2 --> a13
  a14 -- 7 --> a11
  a14 -- 2 --> a15
  a14 -- 2 --> a2
  a14 -- 2 --> a3
  a14 -- 1 --> a0
  a7 -- 1 --> a10
  a7 -- 1 --> a9
  a7 -- 2 --> a8
  a7 -- 3 --> a4
  a7 -- 2 --> a1
  a7 -- 1 --> a2
  a7 -- 1 --> a0
  a7 -- 1 --> a5
  a19 -- 3 --> a9
  a19 -- 3 --> a4
  a19 -- 1 --> a1
  a19 -- 3 --> a13
  a19 -- 5 --> a11
  a19 -- 9 --> a14
  a19 -- 1 --> a3
  a19 -- 3 --> a5
  a2 -- 1 --> a4
  a2 -- 1 --> a1
  a2 -- 1 --> a3
  a2 -- 1 --> a0
  a3 -- 2 --> a4
  a3 -- 5 --> a1
  a3 -- 2 --> a0
  a5 -- 3 --> a8
  a5 -- 2 --> a4
  a5 -- 3 --> a1
  a5 -- 2 --> a11
  a5 -- 3 --> a14
  a5 -- 2 --> a7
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
  n82(["zip"])
  n93(["color"])
  n94(["geom2d"])
  n95(["geom3d"])
  n96(["svg"])
  n100(["image"])
  n133(["math/stats"])
  n134(["graph"])
  n156(["calendar"])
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
  n20 -.-> n156
  n21 -.-> n156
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
  n25 -.-> n156
  n26 -.-> n39
  n28 -.-> n156
  n28 -.-> n133
  n29 -.-> n82
  n29 -.-> n54
  n30 -.-> n94
  n30 -.-> n100
  n30 -.-> n51
  n31 -.-> n82
  n31 -.-> n54
  n31 -.-> n55
  n32 -.-> n96
  n32 -.-> n95
  n32 -.-> n100
  n32 -.-> n51
  n33 -.-> n13
  n33 -.-> n4
  n33 -.-> n93
  n33 -.-> n134
  n34 -.-> n39
  n34 -.-> n134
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
  n65(["net/addr"])
  n70(["http"])
  n77(["digest"])
  n79(["pki"])
  n93(["color"])
  n97(["svg/draw"])
  n132(["math/float"])
  n136(["math/realinf"])
  n156(["calendar"])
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
  n36 -.-> n65
  n37 -.-> n1
  n37 -.-> n11
  n39 -.-> n12
  n39 -.-> n13
  n43 -.-> n6
  n43 -.-> n18
  n48 -.-> n77
  n49 -.-> n14
  n49 -.-> n93
  n49 -.-> n4
  n49 -.-> n5
  n52 -.-> n97
  n53 -.-> n132
  n53 -.-> n136
  n54 -.-> n79
  n55 -.-> n77
  n55 -.-> n156
  n55 -.-> n24
  n56 -.-> n70
```

## Concurrency

```mermaid
flowchart TD
  n57["concurrent/lock"]
  n58["concurrent/channel"]
  n59["concurrent/task"]
  n60["concurrent/sync"]
  n61["concurrent/scope"]
  n62["concurrent/actor"]
  n63["concurrent/polyml"]
  n64["concurrent/stm"]
  n0(["basis"])
  n58 --> n57
  n59 --> n57
  n60 --> n57
  n61 --> n57
  n63 --> n60
  n64 --> n57
  n57 -.-> n0
  n62 -.-> n0
```

## Networking and protocols

```mermaid
flowchart TD
  n65["net/addr"]
  n66["net"]
  n67["net/sim"]
  n68["tls"]
  n69["quic"]
  n70["http"]
  n71["zmtp"]
  n72["jsonrpc"]
  n73["lsp"]
  n74["dap"]
  n75["jupyter"]
  n76["midi/net"]
  n0(["basis"])
  n1(["collections"])
  n2(["binary"])
  n6(["random"])
  n18(["json"])
  n36(["uri"])
  n78(["crypto"])
  n79(["pki"])
  n80(["compress"])
  n92(["midi"])
  n66 --> n65
  n67 --> n66
  n68 --> n66
  n69 --> n68
  n70 --> n69
  n71 --> n66
  n73 --> n72
  n74 --> n72
  n75 --> n71
  n76 --> n66
  n65 -.-> n0
  n66 -.-> n1
  n67 -.-> n6
  n68 -.-> n79
  n70 -.-> n18
  n70 -.-> n80
  n71 -.-> n2
  n72 -.-> n18
  n73 -.-> n36
  n75 -.-> n18
  n75 -.-> n78
  n76 -.-> n92
```

## Cryptography and digests

```mermaid
flowchart TD
  n77["digest"]
  n78["crypto"]
  n79["pki"]
  n0(["basis"])
  n2(["binary"])
  n25(["asn1"])
  n36(["uri"])
  n78 --> n77
  n79 --> n78
  n77 -.-> n0
  n78 -.-> n2
  n79 -.-> n36
  n79 -.-> n25
```

## Compression and archives

```mermaid
flowchart TD
  n80["compress"]
  n81["archive"]
  n82["zip"]
  n83["arj"]
  n84["lha"]
  n85["7z"]
  n86["tar"]
  n1(["collections"])
  n2(["binary"])
  n3(["checksum"])
  n6(["random"])
  n12(["encoding"])
  n14(["pretty"])
  n77(["digest"])
  n78(["crypto"])
  n156(["calendar"])
  n82 --> n80
  n82 --> n81
  n83 --> n80
  n83 --> n81
  n84 --> n80
  n84 --> n81
  n85 --> n80
  n85 --> n81
  n86 --> n80
  n86 --> n81
  n80 -.-> n2
  n80 -.-> n1
  n80 -.-> n77
  n80 -.-> n3
  n81 -.-> n156
  n81 -.-> n14
  n82 -.-> n12
  n82 -.-> n6
  n82 -.-> n78
  n83 -.-> n12
  n84 -.-> n12
  n85 -.-> n12
  n85 -.-> n6
  n85 -.-> n78
```

## Audio and MIDI

```mermaid
flowchart TD
  n87["riff"]
  n88["ogg"]
  n89["audio"]
  n90["wav"]
  n91["flac"]
  n92["midi"]
  n2(["binary"])
  n3(["checksum"])
  n11(["unicode"])
  n12(["encoding"])
  n18(["json"])
  n39(["xml"])
  n77(["digest"])
  n132(["math/float"])
  n135(["rational"])
  n90 --> n87
  n90 --> n89
  n91 --> n88
  n91 --> n89
  n92 --> n87
  n87 -.-> n2
  n87 -.-> n12
  n88 -.-> n2
  n88 -.-> n11
  n88 -.-> n3
  n89 -.-> n132
  n91 -.-> n77
  n92 -.-> n18
  n92 -.-> n39
  n92 -.-> n135
```

## Graphics

```mermaid
flowchart TD
  n93["color"]
  n94["geom2d"]
  n95["geom3d"]
  n96["svg"]
  n97["svg/draw"]
  n98["icc"]
  n99["exif"]
  n100["image"]
  n101["png"]
  n102["jpeg"]
  n103["tiff"]
  n104["opentype"]
  n105["font"]
  n106["draw"]
  n107["pdf"]
  n108["pdf/draw"]
  n109["pdf/xmp"]
  n110["viz"]
  n111["plot"]
  n112["graphviz"]
  n113["dot/viz"]
  n114["graphio/viz"]
  n115["chem/draw"]
  n116["mesh"]
  n117["mesh/io"]
  n118["mesh/draw"]
  n0(["basis"])
  n1(["collections"])
  n2(["binary"])
  n3(["checksum"])
  n4(["source"])
  n5(["io"])
  n11(["unicode"])
  n12(["encoding"])
  n18(["json"])
  n33(["dot"])
  n34(["graphio"])
  n39(["xml"])
  n40(["xlink"])
  n55(["rdf"])
  n77(["digest"])
  n80(["compress"])
  n82(["zip"])
  n132(["math/float"])
  n133(["math/stats"])
  n134(["graph"])
  n156(["calendar"])
  n202(["chem"])
  n95 --> n94
  n96 --> n94
  n97 --> n101
  n97 --> n106
  n97 --> n96
  n98 --> n93
  n100 --> n98
  n101 --> n99
  n101 --> n100
  n102 --> n99
  n102 --> n100
  n103 --> n102
  n104 --> n94
  n105 --> n104
  n105 --> n100
  n106 --> n95
  n106 --> n105
  n107 --> n103
  n107 --> n104
  n108 --> n106
  n108 --> n107
  n109 --> n107
  n110 --> n106
  n111 --> n110
  n112 --> n110
  n113 --> n112
  n114 --> n112
  n115 --> n97
  n115 --> n110
  n116 --> n95
  n117 --> n101
  n117 --> n102
  n117 --> n116
  n118 --> n110
  n118 --> n116
  n93 -.-> n11
  n93 -.-> n1
  n94 -.-> n0
  n96 -.-> n80
  n96 -.-> n40
  n98 -.-> n2
  n98 -.-> n77
  n98 -.-> n12
  n99 -.-> n2
  n99 -.-> n1
  n101 -.-> n80
  n101 -.-> n5
  n102 -.-> n5
  n103 -.-> n80
  n104 -.-> n2
  n104 -.-> n1
  n104 -.-> n12
  n105 -.-> n3
  n105 -.-> n5
  n107 -.-> n39
  n109 -.-> n55
  n111 -.-> n133
  n111 -.-> n156
  n112 -.-> n132
  n112 -.-> n134
  n113 -.-> n33
  n114 -.-> n34
  n115 -.-> n202
  n116 -.-> n132
  n116 -.-> n134
  n116 -.-> n4
  n117 -.-> n82
  n117 -.-> n18
  n117 -.-> n39
```

## Geospatial and GIS

```mermaid
flowchart TD
  n119["gis"]
  n120["gis/io"]
  n121["gis/sqlite"]
  n122["gis/raster"]
  n123["gis/viz"]
  n124["gis/geoip"]
  n125["gis/network"]
  n18(["json"])
  n39(["xml"])
  n65(["net/addr"])
  n82(["zip"])
  n94(["geom2d"])
  n103(["tiff"])
  n110(["viz"])
  n126(["sqlite"])
  n132(["math/float"])
  n134(["graph"])
  n120 --> n119
  n121 --> n119
  n122 --> n119
  n123 --> n119
  n124 --> n119
  n125 --> n120
  n119 -.-> n94
  n119 -.-> n132
  n120 -.-> n18
  n120 -.-> n39
  n120 -.-> n82
  n121 -.-> n126
  n122 -.-> n103
  n123 -.-> n110
  n124 -.-> n65
  n125 -.-> n134
```

## Databases

```mermaid
flowchart TD
  n126["sqlite"]
  n127["rdf/sqlite"]
  n128["relation"]
  n129["cube"]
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
  n156(["calendar"])
  n127 --> n126
  n128 --> n126
  n129 --> n128
  n126 -.-> n12
  n126 -.-> n18
  n126 -.-> n156
  n126 -.-> n6
  n126 -.-> n37
  n126 -.-> n36
  n127 -.-> n55
  n128 -.-> n24
  n128 -.-> n3
  n129 -.-> n39
  n129 -.-> n28
```

## Mathematics, time, and finance

```mermaid
flowchart TD
  n130["math/algebra"]
  n131["math/nt"]
  n132["math/float"]
  n133["math/stats"]
  n134["graph"]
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
  n149["sparse"]
  n150["sparse/io"]
  n151["sparse/plot"]
  n152["autograd"]
  n153["fft"]
  n154["fft/autograd"]
  n155["fft/plot"]
  n156["calendar"]
  n157["finance"]
  n158["stats"]
  n159["stats/relation"]
  n160["stats/io"]
  n161["stats/plot"]
  n0(["basis"])
  n1(["collections"])
  n3(["checksum"])
  n5(["io"])
  n6(["random"])
  n11(["unicode"])
  n14(["pretty"])
  n77(["digest"])
  n80(["compress"])
  n82(["zip"])
  n89(["audio"])
  n97(["svg/draw"])
  n100(["image"])
  n108(["pdf/draw"])
  n111(["plot"])
  n128(["relation"])
  n164(["fd"])
  n165(["simplex"])
  n130 --> n135
  n131 --> n136
  n132 --> n147
  n133 --> n132
  n134 --> n149
  n136 --> n130
  n137 --> n131
  n138 --> n137
  n139 --> n137
  n140 --> n139
  n141 --> n140
  n142 --> n138
  n142 --> n140
  n143 --> n142
  n144 --> n143
  n145 --> n141
  n145 --> n144
  n146 --> n145
  n147 --> n135
  n148 --> n136
  n149 --> n147
  n150 --> n149
  n151 --> n149
  n152 --> n132
  n153 --> n132
  n154 --> n152
  n154 --> n153
  n155 --> n153
  n156 --> n135
  n157 --> n133
  n157 --> n156
  n158 --> n149
  n158 --> n133
  n158 --> n152
  n159 --> n158
  n160 --> n148
  n160 --> n158
  n161 --> n158
  n130 -.-> n5
  n131 -.-> n6
  n134 -.-> n165
  n134 -.-> n164
  n135 -.-> n0
  n136 -.-> n1
  n142 -.-> n80
  n146 -.-> n111
  n146 -.-> n97
  n146 -.-> n108
  n147 -.-> n1
  n147 -.-> n6
  n147 -.-> n14
  n147 -.-> n5
  n148 -.-> n82
  n148 -.-> n100
  n148 -.-> n89
  n148 -.-> n128
  n150 -.-> n82
  n151 -.-> n111
  n155 -.-> n111
  n156 -.-> n11
  n156 -.-> n1
  n156 -.-> n5
  n157 -.-> n77
  n157 -.-> n3
  n159 -.-> n128
  n161 -.-> n111
```

## Logic and solvers

```mermaid
flowchart TD
  n162["logic"]
  n163["bdd"]
  n164["fd"]
  n165["simplex"]
  n1(["collections"])
  n33(["dot"])
  n77(["digest"])
  n130(["math/algebra"])
  n135(["rational"])
  n162 --> n163
  n162 -.-> n77
  n162 -.-> n33
  n162 -.-> n130
  n163 -.-> n1
  n164 -.-> n1
  n165 -.-> n1
  n165 -.-> n135
```

## Machine learning, NLP, and vision

```mermaid
flowchart TD
  n166["nn"]
  n167["nn/onnx"]
  n168["nn/llm"]
  n169["ml"]
  n170["ml/io"]
  n171["ml/relation"]
  n172["ml/plot"]
  n203["nlp"]
  n204["nlp/speech"]
  n205["nlp/viz"]
  n206["nlp/rel"]
  n6(["random"])
  n12(["encoding"])
  n18(["json"])
  n37(["regex"])
  n39(["xml"])
  n80(["compress"])
  n96(["svg"])
  n110(["viz"])
  n111(["plot"])
  n128(["relation"])
  n133(["math/stats"])
  n148(["tensor/io"])
  n149(["sparse"])
  n152(["autograd"])
  n167 --> n166
  n168 --> n166
  n170 --> n169
  n171 --> n169
  n172 --> n169
  n204 --> n203
  n205 --> n204
  n206 --> n204
  n166 -.-> n152
  n168 -.-> n148
  n169 -.-> n149
  n169 -.-> n133
  n170 -.-> n39
  n170 -.-> n148
  n171 -.-> n128
  n172 -.-> n111
  n203 -.-> n12
  n203 -.-> n6
  n203 -.-> n37
  n203 -.-> n18
  n203 -.-> n80
  n204 -.-> n39
  n204 -.-> n148
  n205 -.-> n96
  n205 -.-> n110
```

## Compiler and languages

```mermaid
flowchart TD
  n173["compiler"]
  n174["binfmt"]
  n175["binfmt/obj"]
  n176["x64"]
  n177["aarch64"]
  n178["native"]
  n179["link"]
  n180["language/c"]
  n181["language/cpp"]
  n182["language/haskell"]
  n183["language/prolog"]
  n184["language/scheme"]
  n185["language/lisp"]
  n0(["basis"])
  n1(["collections"])
  n2(["binary"])
  n4(["source"])
  n5(["io"])
  n11(["unicode"])
  n18(["json"])
  n23(["sexpr"])
  n77(["digest"])
  n80(["compress"])
  n132(["math/float"])
  n135(["rational"])
  n163(["bdd"])
  n164(["fd"])
  n165(["simplex"])
  n175 --> n174
  n178 --> n176
  n178 --> n177
  n178 --> n174
  n179 --> n177
  n179 --> n174
  n181 --> n180
  n182 --> n181
  n173 -.-> n11
  n173 -.-> n1
  n174 -.-> n2
  n174 -.-> n11
  n174 -.-> n77
  n175 -.-> n80
  n175 -.-> n18
  n176 -.-> n2
  n177 -.-> n0
  n179 -.-> n1
  n180 -.-> n1
  n180 -.-> n5
  n180 -.-> n11
  n182 -.-> n4
  n182 -.-> n135
  n183 -.-> n2
  n183 -.-> n163
  n183 -.-> n165
  n183 -.-> n164
  n183 -.-> n4
  n184 -.-> n132
  n184 -.-> n23
  n185 -.-> n132
  n185 -.-> n163
  n185 -.-> n23
```

## Foreign interfaces

```mermaid
flowchart TD
  n186["ffi/model"]
  n187["ffi/marshal"]
  n188["ffi/runtime"]
  n189["ffi/win32/common"]
  n190["ffi/win32/model"]
  n191["ffi/win32/mock"]
  n192["sdl"]
  n193["ffi/win32/sdldriver"]
  n194["ffi/win32/native"]
  n0(["basis"])
  n2(["binary"])
  n11(["unicode"])
  n18(["json"])
  n180(["language/c"])
  n188 --> n187
  n190 --> n189
  n191 --> n190
  n192 --> n188
  n193 --> n189
  n193 --> n192
  n194 --> n188
  n194 --> n189
  n186 -.-> n18
  n186 -.-> n180
  n187 -.-> n11
  n187 -.-> n2
  n189 -.-> n0
  n190 -.-> n11
```

## Science and engineering

```mermaid
flowchart TD
  n195["astro"]
  n196["astro/plot"]
  n197["astro/relation"]
  n198["bio"]
  n199["bio/viz"]
  n200["bio/graph"]
  n201["bio/rel"]
  n202["chem"]
  n207["units"]
  n208["units/tensor"]
  n209["units/realinf"]
  n210["units/relation"]
  n211["units/plot"]
  n4(["source"])
  n14(["pretty"])
  n18(["json"])
  n39(["xml"])
  n80(["compress"])
  n95(["geom3d"])
  n96(["svg"])
  n111(["plot"])
  n128(["relation"])
  n132(["math/float"])
  n133(["math/stats"])
  n134(["graph"])
  n136(["math/realinf"])
  n152(["autograd"])
  n153(["fft"])
  n156(["calendar"])
  n196 --> n195
  n197 --> n195
  n199 --> n198
  n200 --> n198
  n201 --> n198
  n208 --> n207
  n209 --> n207
  n210 --> n207
  n211 --> n207
  n195 -.-> n80
  n195 -.-> n18
  n195 -.-> n39
  n195 -.-> n156
  n195 -.-> n153
  n196 -.-> n111
  n197 -.-> n128
  n198 -.-> n80
  n198 -.-> n133
  n198 -.-> n18
  n198 -.-> n39
  n199 -.-> n96
  n199 -.-> n111
  n200 -.-> n134
  n201 -.-> n128
  n202 -.-> n132
  n202 -.-> n134
  n202 -.-> n95
  n202 -.-> n80
  n202 -.-> n18
  n202 -.-> n39
  n207 -.-> n14
  n207 -.-> n4
  n207 -.-> n156
  n208 -.-> n152
  n209 -.-> n136
  n210 -.-> n128
  n211 -.-> n111
```

---

<sub>Generated by runedoc; do not edit.</sub>
