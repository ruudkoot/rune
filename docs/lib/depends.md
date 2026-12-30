# What depends on what

[Libraries](README.md)

In each area diagram, a square node is a library in that area (named as `rune --library NAME` takes it)
and a rounded node is a direct dependency in another area. A solid arrow points to a dependency
in the same area, and a dashed arrow points to a dependency in another area.

Every library other than `basis` implicitly depends on `basis`. An arrow that a path of other arrows already implies is left out, so that what
is left is the shape of the libraries rather than a wall of lines: the 1868 requirements between the 250 libraries become 595 arrows, leaving libraries with no other dependencies pointing directly to `basis`.

## The areas

How the areas rest on each other; each node shows an area and how many libraries it has, and
the number on an arrow is how many reduced cross-area dependencies lead from the one to the other.

```mermaid
flowchart LR
  a0["The Basis Library<br>(1)"]
  a1["Data structures, binary, and I/O<br>(6)"]
  a2["Mathematics<br>(42)"]
  a3["Testing<br>(4)"]
  a4["Text and terminals<br>(8)"]
  a5["Data formats<br>(19)"]
  a6["XML and Web<br>(22)"]
  a7["Networking and protocols<br>(12)"]
  a8["Cryptography and digests<br>(3)"]
  a9["Compression and archives<br>(7)"]
  a10["Audio and MIDI<br>(6)"]
  a11["Graphics<br>(27)"]
  a12["Science and engineering<br>(19)"]
  a13["Geospatial and GIS<br>(8)"]
  a14["Databases<br>(4)"]
  a15["Numerical computing and statistics<br>(18)"]
  a16["Time and finance<br>(3)"]
  a17["Logic and solvers<br>(5)"]
  a18["Machine learning and NLP<br>(14)"]
  a19["Compiler and languages<br>(13)"]
  a20["Foreign interfaces<br>(9)"]
  a10 -- 1 --> a8
  a10 -- 1 --> a5
  a10 -- 6 --> a1
  a10 -- 2 --> a2
  a10 -- 2 --> a4
  a10 -- 1 --> a6
  a19 -- 1 --> a9
  a19 -- 1 --> a8
  a19 -- 3 --> a5
  a19 -- 11 --> a1
  a19 -- 4 --> a17
  a19 -- 3 --> a2
  a19 -- 3 --> a4
  a19 -- 1 --> a0
  a9 -- 3 --> a8
  a9 -- 3 --> a1
  a9 -- 2 --> a2
  a9 -- 5 --> a4
  a9 -- 1 --> a16
  a8 -- 1 --> a5
  a8 -- 1 --> a1
  a8 -- 1 --> a0
  a8 -- 1 --> a6
  a5 -- 2 --> a9
  a5 -- 11 --> a1
  a5 -- 6 --> a11
  a5 -- 2 --> a2
  a5 -- 1 --> a15
  a5 -- 8 --> a4
  a5 -- 4 --> a16
  a5 -- 8 --> a6
  a1 -- 2 --> a4
  a1 -- 3 --> a0
  a14 -- 3 --> a5
  a14 -- 1 --> a1
  a14 -- 1 --> a2
  a14 -- 2 --> a4
  a14 -- 1 --> a16
  a14 -- 4 --> a6
  a20 -- 1 --> a19
  a20 -- 1 --> a5
  a20 -- 1 --> a1
  a20 -- 2 --> a4
  a20 -- 1 --> a0
  a13 -- 1 --> a9
  a13 -- 2 --> a5
  a13 -- 2 --> a1
  a13 -- 1 --> a14
  a13 -- 3 --> a11
  a13 -- 2 --> a2
  a13 -- 1 --> a7
  a13 -- 1 --> a4
  a13 -- 1 --> a6
  a11 -- 4 --> a9
  a11 -- 1 --> a8
  a11 -- 3 --> a5
  a11 -- 11 --> a1
  a11 -- 5 --> a2
  a11 -- 3 --> a15
  a11 -- 3 --> a4
  a11 -- 1 --> a0
  a11 -- 4 --> a6
  a17 -- 1 --> a8
  a17 -- 1 --> a5
  a17 -- 5 --> a1
  a17 -- 1 --> a2
  a18 -- 1 --> a10
  a18 -- 1 --> a9
  a18 -- 3 --> a5
  a18 -- 1 --> a1
  a18 -- 2 --> a14
  a18 -- 2 --> a11
  a18 -- 1 --> a2
  a18 -- 6 --> a15
  a18 -- 3 --> a4
  a18 -- 3 --> a6
  a2 -- 1 --> a9
  a2 -- 1 --> a8
  a2 -- 5 --> a1
  a2 -- 3 --> a11
  a2 -- 3 --> a17
  a2 -- 1 --> a15
  a2 -- 1 --> a4
  a2 -- 2 --> a0
  a7 -- 1 --> a10
  a7 -- 1 --> a9
  a7 -- 2 --> a8
  a7 -- 3 --> a5
  a7 -- 2 --> a1
  a7 -- 1 --> a2
  a7 -- 1 --> a0
  a7 -- 1 --> a6
  a15 -- 1 --> a10
  a15 -- 1 --> a9
  a15 -- 1 --> a5
  a15 -- 2 --> a1
  a15 -- 2 --> a14
  a15 -- 4 --> a11
  a15 -- 4 --> a2
  a15 -- 1 --> a4
  a12 -- 3 --> a9
  a12 -- 3 --> a5
  a12 -- 3 --> a1
  a12 -- 3 --> a14
  a12 -- 7 --> a11
  a12 -- 4 --> a2
  a12 -- 7 --> a15
  a12 -- 1 --> a4
  a12 -- 1 --> a16
  a12 -- 3 --> a6
  a3 -- 1 --> a5
  a3 -- 1 --> a1
  a3 -- 1 --> a2
  a3 -- 1 --> a4
  a4 -- 2 --> a5
  a4 -- 5 --> a1
  a4 -- 2 --> a0
  a16 -- 1 --> a8
  a16 -- 3 --> a1
  a16 -- 1 --> a11
  a16 -- 1 --> a2
  a16 -- 2 --> a15
  a16 -- 1 --> a4
  a6 -- 3 --> a8
  a6 -- 2 --> a5
  a6 -- 3 --> a1
  a6 -- 2 --> a11
  a6 -- 3 --> a2
  a6 -- 2 --> a7
  a6 -- 5 --> a4
  a6 -- 1 --> a16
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

## Mathematics

```mermaid
flowchart TD
  n7["random"]
  n129["math/algebra"]
  n130["math/data"]
  n131["math/nt"]
  n132["math/float"]
  n133["graph"]
  n134["graph/exact"]
  n135["graph/sparse"]
  n136["rational"]
  n137["math/realinf"]
  n138["math/poly"]
  n139["math/padic"]
  n140["math/linalg"]
  n141["math/group"]
  n142["math/nf"]
  n143["math/ncalg"]
  n144["math/rep"]
  n145["math/lie"]
  n146["math/commalg"]
  n147["math/funfield"]
  n148["math/topology"]
  n149["math/polytope"]
  n150["math/scheme"]
  n151["math/csa"]
  n152["math/curve"]
  n153["math/modform"]
  n154["math/lfun"]
  n155["math/comb"]
  n156["math/code"]
  n157["compat/pari"]
  n158["compat/pari/plot"]
  n159["compat/magma/group"]
  n160["compat/magma/alg"]
  n161["compat/magma/rep"]
  n162["compat/magma/lie"]
  n163["compat/magma/commalg"]
  n164["compat/magma/fields"]
  n165["compat/magma/geom"]
  n166["compat/magma/arith"]
  n167["compat/magma/discrete"]
  n168["compat/magma"]
  n169["sparse/exact"]
  n0(["basis"])
  n1(["collections"])
  n5(["io"])
  n16(["pretty/repl"])
  n73(["digest"])
  n76(["compress"])
  n93(["svg/draw"])
  n104(["pdf/draw"])
  n107(["plot"])
  n176(["sparse"])
  n194(["fd"])
  n195(["simplex"])
  n129 --> n136
  n129 --> n7
  n130 --> n129
  n131 --> n137
  n132 --> n129
  n133 --> n7
  n134 --> n133
  n135 --> n133
  n137 --> n129
  n138 --> n131
  n139 --> n140
  n140 --> n138
  n140 --> n169
  n141 --> n140
  n142 --> n139
  n142 --> n141
  n143 --> n140
  n144 --> n139
  n144 --> n141
  n145 --> n143
  n145 --> n144
  n146 --> n140
  n147 --> n140
  n148 --> n140
  n149 --> n133
  n149 --> n140
  n150 --> n146
  n150 --> n147
  n150 --> n149
  n151 --> n143
  n151 --> n142
  n151 --> n147
  n152 --> n146
  n152 --> n151
  n153 --> n152
  n154 --> n153
  n155 --> n134
  n155 --> n140
  n156 --> n133
  n156 --> n147
  n157 --> n130
  n157 --> n154
  n158 --> n157
  n159 --> n130
  n159 --> n141
  n160 --> n143
  n161 --> n143
  n161 --> n144
  n162 --> n145
  n163 --> n146
  n164 --> n142
  n164 --> n147
  n165 --> n130
  n165 --> n148
  n165 --> n150
  n166 --> n154
  n167 --> n144
  n167 --> n142
  n167 --> n149
  n167 --> n155
  n167 --> n156
  n168 --> n159
  n168 --> n160
  n168 --> n161
  n168 --> n162
  n168 --> n163
  n168 --> n164
  n168 --> n165
  n168 --> n166
  n168 --> n167
  n169 --> n129
  n7 -.-> n0
  n130 -.-> n5
  n130 -.-> n76
  n132 -.-> n1
  n133 -.-> n1
  n134 -.-> n195
  n134 -.-> n194
  n135 -.-> n176
  n136 -.-> n0
  n137 -.-> n1
  n137 -.-> n16
  n149 -.-> n195
  n156 -.-> n73
  n158 -.-> n107
  n158 -.-> n93
  n158 -.-> n104
  n169 -.-> n1
```

## Testing

```mermaid
flowchart TD
  n8["test/property"]
  n9["test/property/basis"]
  n10["test/unit"]
  n11["test/runner"]
  n1(["collections"])
  n7(["random"])
  n19(["terminal"])
  n20(["json"])
  n9 --> n8
  n10 --> n8
  n11 --> n10
  n8 -.-> n7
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
  n133(["graph"])
  n183(["calendar"])
  n186(["stats/core"])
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
  n22 -.-> n183
  n23 -.-> n183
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
  n28 -.-> n183
  n29 -.-> n43
  n31 -.-> n183
  n31 -.-> n186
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
  n37 -.-> n133
  n38 -.-> n43
  n38 -.-> n133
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
  n132(["math/float"])
  n137(["math/realinf"])
  n183(["calendar"])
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
  n57 -.-> n132
  n57 -.-> n137
  n58 -.-> n75
  n59 -.-> n73
  n59 -.-> n183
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
  n183(["calendar"])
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
  n77 -.-> n183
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
  n12(["unicode"])
  n13(["encoding"])
  n20(["json"])
  n43(["xml"])
  n73(["digest"])
  n132(["math/float"])
  n136(["rational"])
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
  n85 -.-> n132
  n86 -.-> n5
  n87 -.-> n5
  n87 -.-> n73
  n88 -.-> n20
  n88 -.-> n43
  n88 -.-> n136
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
  n20(["json"])
  n37(["dot/graph"])
  n38(["graphio"])
  n43(["xml"])
  n44(["xlink"])
  n59(["rdf"])
  n73(["digest"])
  n76(["compress"])
  n78(["zip"])
  n133(["graph"])
  n136(["rational"])
  n176(["sparse"])
  n186(["stats/core"])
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
  n106 -.-> n7
  n107 -.-> n186
  n108 -.-> n176
  n108 -.-> n133
  n109 -.-> n37
  n110 -.-> n38
  n112 -.-> n1
  n112 -.-> n7
  n113 -.-> n136
  n114 -.-> n176
  n114 -.-> n133
  n115 -.-> n78
  n115 -.-> n20
  n115 -.-> n43
```

## Science and engineering

```mermaid
flowchart TD
  n111["chem/draw"]
  n226["astro"]
  n227["astro/io"]
  n228["astro/ephem"]
  n229["astro/healpix"]
  n230["astro/plot"]
  n231["astro/relation"]
  n232["bio"]
  n233["bio/io"]
  n234["bio/plot"]
  n235["bio/graph"]
  n236["bio/relation"]
  n237["chem"]
  n238["chem/io"]
  n245["units"]
  n246["units/tensor"]
  n247["units/realinf"]
  n248["units/relation"]
  n249["units/plot"]
  n3(["checksum"])
  n4(["source"])
  n6(["suffix"])
  n16(["pretty/repl"])
  n20(["json"])
  n43(["xml"])
  n76(["compress"])
  n91(["geom3d"])
  n93(["svg/draw"])
  n106(["viz"])
  n107(["plot"])
  n112(["mesh"])
  n127(["relation"])
  n133(["graph"])
  n137(["math/realinf"])
  n140(["math/linalg"])
  n170(["tensor"])
  n179(["autograd"])
  n180(["fft"])
  n183(["calendar"])
  n186(["stats/core"])
  n111 --> n238
  n226 --> n245
  n227 --> n226
  n228 --> n226
  n229 --> n227
  n230 --> n228
  n230 --> n229
  n231 --> n227
  n233 --> n232
  n234 --> n233
  n235 --> n233
  n236 --> n233
  n237 --> n245
  n238 --> n237
  n246 --> n245
  n247 --> n245
  n248 --> n245
  n249 --> n245
  n111 -.-> n93
  n111 -.-> n106
  n226 -.-> n91
  n226 -.-> n186
  n226 -.-> n170
  n227 -.-> n76
  n227 -.-> n20
  n227 -.-> n43
  n229 -.-> n180
  n230 -.-> n107
  n231 -.-> n127
  n232 -.-> n186
  n232 -.-> n170
  n232 -.-> n6
  n233 -.-> n76
  n233 -.-> n20
  n233 -.-> n43
  n234 -.-> n107
  n235 -.-> n133
  n236 -.-> n127
  n237 -.-> n3
  n237 -.-> n140
  n237 -.-> n170
  n237 -.-> n133
  n237 -.-> n112
  n238 -.-> n76
  n238 -.-> n20
  n238 -.-> n43
  n245 -.-> n16
  n245 -.-> n4
  n245 -.-> n183
  n246 -.-> n179
  n247 -.-> n137
  n248 -.-> n127
  n249 -.-> n107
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
  n124["gis/network/io"]
  n2(["binary"])
  n5(["io"])
  n16(["pretty/repl"])
  n20(["json"])
  n27(["protobuf"])
  n43(["xml"])
  n61(["net/addr"])
  n78(["zip"])
  n90(["geom2d"])
  n99(["tiff"])
  n106(["viz"])
  n125(["sqlite"])
  n132(["math/float"])
  n133(["graph"])
  n118 --> n117
  n119 --> n117
  n120 --> n117
  n121 --> n117
  n122 --> n117
  n123 --> n117
  n124 --> n118
  n124 --> n123
  n117 -.-> n2
  n117 -.-> n16
  n117 -.-> n90
  n117 -.-> n132
  n118 -.-> n20
  n118 -.-> n43
  n118 -.-> n78
  n118 -.-> n27
  n119 -.-> n125
  n120 -.-> n99
  n121 -.-> n106
  n122 -.-> n61
  n122 -.-> n5
  n123 -.-> n133
```

## Databases

```mermaid
flowchart TD
  n125["sqlite"]
  n126["rdf/sqlite"]
  n127["relation"]
  n128["cube"]
  n3(["checksum"])
  n7(["random"])
  n13(["encoding"])
  n16(["pretty/repl"])
  n20(["json"])
  n26(["csv"])
  n31(["formula"])
  n40(["uri"])
  n41(["regex"])
  n43(["xml"])
  n59(["rdf"])
  n183(["calendar"])
  n126 --> n125
  n127 --> n125
  n128 --> n127
  n125 -.-> n13
  n125 -.-> n20
  n125 -.-> n183
  n125 -.-> n7
  n125 -.-> n41
  n125 -.-> n40
  n126 -.-> n59
  n127 -.-> n16
  n127 -.-> n26
  n127 -.-> n3
  n128 -.-> n43
  n128 -.-> n31
```

## Numerical computing and statistics

```mermaid
flowchart TD
  n170["tensor"]
  n171["tensor/io"]
  n172["tensor/image"]
  n173["tensor/audio"]
  n174["tensor/relation"]
  n175["tensor/realinf"]
  n176["sparse"]
  n177["sparse/io"]
  n178["sparse/plot"]
  n179["autograd"]
  n180["fft"]
  n181["fft/autograd"]
  n182["fft/plot"]
  n186["stats/core"]
  n187["stats"]
  n188["stats/relation"]
  n189["stats/io"]
  n190["stats/plot"]
  n2(["binary"])
  n5(["io"])
  n16(["pretty/repl"])
  n20(["json"])
  n78(["zip"])
  n85(["audio"])
  n96(["image"])
  n107(["plot"])
  n127(["relation"])
  n132(["math/float"])
  n137(["math/realinf"])
  n169(["sparse/exact"])
  n171 --> n170
  n172 --> n170
  n173 --> n170
  n174 --> n170
  n175 --> n170
  n176 --> n170
  n177 --> n171
  n177 --> n176
  n178 --> n176
  n179 --> n170
  n180 --> n170
  n180 --> n186
  n181 --> n179
  n181 --> n180
  n182 --> n180
  n187 --> n176
  n187 --> n180
  n187 --> n179
  n188 --> n187
  n189 --> n171
  n189 --> n187
  n190 --> n187
  n170 -.-> n2
  n170 -.-> n16
  n170 -.-> n132
  n171 -.-> n78
  n171 -.-> n20
  n172 -.-> n96
  n173 -.-> n85
  n174 -.-> n127
  n175 -.-> n137
  n176 -.-> n5
  n176 -.-> n169
  n178 -.-> n107
  n182 -.-> n107
  n186 -.-> n132
  n188 -.-> n127
  n190 -.-> n107
```

## Time and finance

```mermaid
flowchart TD
  n183["calendar"]
  n184["calendar/plot"]
  n185["finance"]
  n1(["collections"])
  n3(["checksum"])
  n5(["io"])
  n12(["unicode"])
  n73(["digest"])
  n107(["plot"])
  n136(["rational"])
  n170(["tensor"])
  n186(["stats/core"])
  n184 --> n183
  n185 --> n183
  n183 -.-> n12
  n183 -.-> n136
  n183 -.-> n1
  n183 -.-> n5
  n184 -.-> n107
  n185 -.-> n73
  n185 -.-> n3
  n185 -.-> n186
  n185 -.-> n170
```

## Logic and solvers

```mermaid
flowchart TD
  n191["logic/rewrite"]
  n192["logic"]
  n193["bdd"]
  n194["fd"]
  n195["simplex"]
  n1(["collections"])
  n2(["binary"])
  n36(["dot"])
  n73(["digest"])
  n136(["rational"])
  n192 --> n193
  n192 --> n191
  n191 -.-> n1
  n191 -.-> n73
  n192 -.-> n2
  n192 -.-> n36
  n193 -.-> n1
  n194 -.-> n1
  n195 -.-> n1
  n195 -.-> n136
```

## Machine learning and NLP

```mermaid
flowchart TD
  n196["nn"]
  n197["nn/onnx"]
  n198["nn/llm"]
  n199["nn/whisper"]
  n200["ml"]
  n201["ml/io"]
  n202["ml/relation"]
  n203["ml/plot"]
  n239["nlp"]
  n240["nlp/tokenizers"]
  n241["nlp/morph"]
  n242["nlp/speech"]
  n243["nlp/draw"]
  n244["nlp/relation"]
  n6(["suffix"])
  n7(["random"])
  n13(["encoding"])
  n16(["pretty/repl"])
  n20(["json"])
  n27(["protobuf"])
  n41(["regex"])
  n43(["xml"])
  n76(["compress"])
  n85(["audio"])
  n106(["viz"])
  n107(["plot"])
  n127(["relation"])
  n171(["tensor/io"])
  n176(["sparse"])
  n179(["autograd"])
  n180(["fft"])
  n186(["stats/core"])
  n197 --> n196
  n198 --> n196
  n198 --> n240
  n199 --> n242
  n199 --> n198
  n201 --> n200
  n202 --> n200
  n203 --> n200
  n240 --> n239
  n241 --> n239
  n242 --> n239
  n243 --> n240
  n243 --> n242
  n244 --> n241
  n244 --> n242
  n196 -.-> n171
  n196 -.-> n179
  n197 -.-> n27
  n200 -.-> n176
  n200 -.-> n186
  n201 -.-> n43
  n201 -.-> n171
  n202 -.-> n127
  n203 -.-> n107
  n239 -.-> n6
  n239 -.-> n7
  n239 -.-> n41
  n239 -.-> n20
  n239 -.-> n16
  n240 -.-> n13
  n240 -.-> n27
  n241 -.-> n13
  n241 -.-> n76
  n242 -.-> n43
  n242 -.-> n85
  n242 -.-> n180
  n243 -.-> n106
  n244 -.-> n127
```

## Compiler and languages

```mermaid
flowchart TD
  n204["compiler"]
  n205["binfmt"]
  n206["binfmt/obj"]
  n207["x64"]
  n208["aarch64"]
  n209["native"]
  n210["link"]
  n211["language/c"]
  n212["language/cpp"]
  n213["language/haskell"]
  n214["language/prolog"]
  n215["language/scheme"]
  n216["language/lisp"]
  n0(["basis"])
  n1(["collections"])
  n2(["binary"])
  n4(["source"])
  n5(["io"])
  n12(["unicode"])
  n20(["json"])
  n25(["sexpr"])
  n73(["digest"])
  n76(["compress"])
  n132(["math/float"])
  n136(["rational"])
  n193(["bdd"])
  n194(["fd"])
  n195(["simplex"])
  n206 --> n205
  n209 --> n207
  n209 --> n208
  n209 --> n205
  n210 --> n208
  n210 --> n205
  n212 --> n211
  n213 --> n212
  n204 -.-> n12
  n204 -.-> n1
  n205 -.-> n2
  n205 -.-> n12
  n205 -.-> n73
  n206 -.-> n76
  n206 -.-> n20
  n207 -.-> n2
  n208 -.-> n0
  n210 -.-> n1
  n211 -.-> n1
  n211 -.-> n5
  n211 -.-> n12
  n213 -.-> n4
  n213 -.-> n136
  n214 -.-> n2
  n214 -.-> n193
  n214 -.-> n195
  n214 -.-> n194
  n214 -.-> n4
  n215 -.-> n2
  n215 -.-> n132
  n215 -.-> n25
  n216 -.-> n132
  n216 -.-> n193
  n216 -.-> n5
  n216 -.-> n25
```

## Foreign interfaces

```mermaid
flowchart TD
  n217["ffi/model"]
  n218["ffi/marshal"]
  n219["ffi/runtime"]
  n220["ffi/win32/common"]
  n221["ffi/win32/model"]
  n222["ffi/win32/mock"]
  n223["sdl"]
  n224["ffi/win32/sdldriver"]
  n225["ffi/win32/native"]
  n0(["basis"])
  n2(["binary"])
  n12(["unicode"])
  n20(["json"])
  n211(["language/c"])
  n219 --> n218
  n221 --> n220
  n222 --> n221
  n223 --> n219
  n224 --> n220
  n224 --> n223
  n225 --> n219
  n225 --> n220
  n217 -.-> n20
  n217 -.-> n211
  n218 -.-> n12
  n218 -.-> n2
  n220 -.-> n0
  n221 -.-> n12
```

---

<sub>Generated by runedoc; do not edit.</sub>
