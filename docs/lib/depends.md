# What depends on what

[Libraries](README.md)

In each area diagram, a square node is a library in that area (named as `rune --library NAME` takes it)
and a rounded node is a direct dependency in another area. A solid arrow points to a dependency
in the same area, and a dashed arrow points to a dependency in another area.

Every library other than `basis` implicitly depends on `basis`. An arrow that a path of other arrows already implies is left out, so that what
is left is the shape of the libraries rather than a wall of lines: the 2163 requirements between the 282 libraries become 662 arrows, leaving libraries with no other dependencies pointing directly to `basis`.

## The areas

How the areas rest on each other; each node shows an area and how many libraries it has, and
the number on an arrow is how many reduced cross-area dependencies lead from the one to the other.

```mermaid
flowchart LR
  a0["The Basis Library<br>(1)"]
  a1["Data structures, binary, and I/O<br>(6)"]
  a2["Mathematics<br>(55)"]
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
  a15["Numerical computing and statistics<br>(36)"]
  a16["Time and finance<br>(3)"]
  a17["Logic and solvers<br>(6)"]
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
  a17 -- 6 --> a1
  a17 -- 2 --> a2
  a18 -- 1 --> a10
  a18 -- 1 --> a9
  a18 -- 3 --> a5
  a18 -- 1 --> a1
  a18 -- 2 --> a14
  a18 -- 2 --> a11
  a18 -- 1 --> a2
  a18 -- 5 --> a15
  a18 -- 3 --> a4
  a18 -- 3 --> a6
  a2 -- 1 --> a9
  a2 -- 1 --> a8
  a2 -- 5 --> a1
  a2 -- 3 --> a11
  a2 -- 3 --> a17
  a2 -- 11 --> a15
  a2 -- 1 --> a4
  a2 -- 2 --> a0
  a2 -- 2 --> a16
  a7 -- 1 --> a10
  a7 -- 1 --> a9
  a7 -- 2 --> a8
  a7 -- 3 --> a5
  a7 -- 2 --> a1
  a7 -- 1 --> a2
  a7 -- 1 --> a0
  a7 -- 1 --> a6
  a15 -- 1 --> a10
  a15 -- 5 --> a9
  a15 -- 5 --> a5
  a15 -- 2 --> a1
  a15 -- 2 --> a14
  a15 -- 6 --> a11
  a15 -- 2 --> a17
  a15 -- 7 --> a2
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
  n168["compat/pari"]
  n169["compat/pari/plot"]
  n170["compat/magma/group"]
  n171["compat/magma/alg"]
  n172["compat/magma/rep"]
  n173["compat/magma/lie"]
  n174["compat/magma/commalg"]
  n175["compat/magma/fields"]
  n176["compat/magma/geom"]
  n177["compat/magma/arith"]
  n178["compat/magma/discrete"]
  n179["compat/magma"]
  n180["compat/nag/base"]
  n181["compat/nag/core"]
  n182["compat/nag/linalg"]
  n183["compat/nag/sparsefft"]
  n184["compat/nag/interp"]
  n185["compat/nag/diffeq"]
  n186["compat/nag/pde"]
  n187["compat/nag/opt"]
  n188["compat/nag/stats"]
  n189["compat/nag/finance"]
  n190["compat/nag"]
  n191["compat/ortools/base"]
  n196["compat/ortools/routing"]
  n199["sparse/exact"]
  n0(["basis"])
  n1(["collections"])
  n5(["io"])
  n16(["pretty/repl"])
  n73(["digest"])
  n76(["compress"])
  n93(["svg/draw"])
  n104(["pdf/draw"])
  n107(["plot"])
  n157(["math/interp"])
  n158(["math/diffeq"])
  n159(["math/pde"])
  n160(["math/opt"])
  n161(["math/opt/io"])
  n165(["math/routing/io"])
  n200(["tensor"])
  n206(["sparse"])
  n210(["fft"])
  n213(["calendar"])
  n215(["finance"])
  n218(["stats"])
  n226(["fd"])
  n227(["simplex"])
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
  n140 --> n199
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
  n168 --> n130
  n168 --> n154
  n169 --> n168
  n170 --> n130
  n170 --> n141
  n171 --> n143
  n172 --> n143
  n172 --> n144
  n173 --> n145
  n174 --> n146
  n175 --> n142
  n175 --> n147
  n176 --> n130
  n176 --> n148
  n176 --> n150
  n177 --> n154
  n178 --> n144
  n178 --> n142
  n178 --> n149
  n178 --> n155
  n178 --> n156
  n179 --> n170
  n179 --> n171
  n179 --> n172
  n179 --> n173
  n179 --> n174
  n179 --> n175
  n179 --> n176
  n179 --> n177
  n179 --> n178
  n180 --> n132
  n181 --> n132
  n190 --> n180
  n190 --> n181
  n190 --> n182
  n190 --> n183
  n190 --> n184
  n190 --> n185
  n190 --> n186
  n190 --> n187
  n190 --> n188
  n190 --> n189
  n199 --> n129
  n7 -.-> n0
  n130 -.-> n5
  n130 -.-> n76
  n132 -.-> n1
  n133 -.-> n1
  n134 -.-> n227
  n134 -.-> n226
  n135 -.-> n206
  n136 -.-> n0
  n137 -.-> n1
  n137 -.-> n16
  n149 -.-> n227
  n156 -.-> n73
  n169 -.-> n107
  n169 -.-> n93
  n169 -.-> n104
  n180 -.-> n213
  n182 -.-> n200
  n183 -.-> n206
  n183 -.-> n210
  n184 -.-> n157
  n185 -.-> n158
  n186 -.-> n159
  n187 -.-> n161
  n188 -.-> n218
  n189 -.-> n215
  n191 -.-> n160
  n196 -.-> n165
  n199 -.-> n1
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
  n213(["calendar"])
  n216(["stats/core"])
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
  n22 -.-> n213
  n23 -.-> n213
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
  n28 -.-> n213
  n29 -.-> n43
  n31 -.-> n213
  n31 -.-> n216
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
  n213(["calendar"])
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
  n59 -.-> n213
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
  n213(["calendar"])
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
  n77 -.-> n213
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
  n206(["sparse"])
  n216(["stats/core"])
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
  n107 -.-> n216
  n108 -.-> n206
  n108 -.-> n133
  n109 -.-> n37
  n110 -.-> n38
  n112 -.-> n1
  n112 -.-> n7
  n113 -.-> n136
  n114 -.-> n206
  n114 -.-> n133
  n115 -.-> n78
  n115 -.-> n20
  n115 -.-> n43
```

## Science and engineering

```mermaid
flowchart TD
  n111["chem/draw"]
  n258["astro"]
  n259["astro/io"]
  n260["astro/ephem"]
  n261["astro/healpix"]
  n262["astro/plot"]
  n263["astro/relation"]
  n264["bio"]
  n265["bio/io"]
  n266["bio/plot"]
  n267["bio/graph"]
  n268["bio/relation"]
  n269["chem"]
  n270["chem/io"]
  n277["units"]
  n278["units/tensor"]
  n279["units/realinf"]
  n280["units/relation"]
  n281["units/plot"]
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
  n200(["tensor"])
  n209(["autograd"])
  n210(["fft"])
  n213(["calendar"])
  n216(["stats/core"])
  n111 --> n270
  n258 --> n277
  n259 --> n258
  n260 --> n258
  n261 --> n259
  n262 --> n260
  n262 --> n261
  n263 --> n259
  n265 --> n264
  n266 --> n265
  n267 --> n265
  n268 --> n265
  n269 --> n277
  n270 --> n269
  n278 --> n277
  n279 --> n277
  n280 --> n277
  n281 --> n277
  n111 -.-> n93
  n111 -.-> n106
  n258 -.-> n91
  n258 -.-> n216
  n258 -.-> n200
  n259 -.-> n76
  n259 -.-> n20
  n259 -.-> n43
  n261 -.-> n210
  n262 -.-> n107
  n263 -.-> n127
  n264 -.-> n216
  n264 -.-> n200
  n264 -.-> n6
  n265 -.-> n76
  n265 -.-> n20
  n265 -.-> n43
  n266 -.-> n107
  n267 -.-> n133
  n268 -.-> n127
  n269 -.-> n3
  n269 -.-> n140
  n269 -.-> n200
  n269 -.-> n133
  n269 -.-> n112
  n270 -.-> n76
  n270 -.-> n20
  n270 -.-> n43
  n277 -.-> n16
  n277 -.-> n4
  n277 -.-> n213
  n278 -.-> n209
  n279 -.-> n137
  n280 -.-> n127
  n281 -.-> n107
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
  n213(["calendar"])
  n126 --> n125
  n127 --> n125
  n128 --> n127
  n125 -.-> n13
  n125 -.-> n20
  n125 -.-> n213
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
  n157["math/interp"]
  n158["math/diffeq"]
  n159["math/pde"]
  n160["math/opt"]
  n161["math/opt/io"]
  n162["math/cpsat"]
  n163["math/cpsat/io"]
  n164["math/routing"]
  n165["math/routing/io"]
  n166["math/combopt"]
  n167["math/combopt/io"]
  n192["compat/ortools/lp"]
  n193["compat/ortools/sat"]
  n194["compat/ortools/flatzinc"]
  n195["compat/ortools/mathopt"]
  n197["compat/ortools/combopt"]
  n198["compat/ortools"]
  n200["tensor"]
  n201["tensor/io"]
  n202["tensor/image"]
  n203["tensor/audio"]
  n204["tensor/relation"]
  n205["tensor/realinf"]
  n206["sparse"]
  n207["sparse/io"]
  n208["sparse/plot"]
  n209["autograd"]
  n210["fft"]
  n211["fft/autograd"]
  n212["fft/plot"]
  n216["stats/core"]
  n217["stats/multivar"]
  n218["stats"]
  n219["stats/relation"]
  n220["stats/io"]
  n221["stats/plot"]
  n2(["binary"])
  n5(["io"])
  n16(["pretty/repl"])
  n20(["json"])
  n27(["protobuf"])
  n76(["compress"])
  n78(["zip"])
  n85(["audio"])
  n96(["image"])
  n107(["plot"])
  n112(["mesh"])
  n127(["relation"])
  n132(["math/float"])
  n134(["graph/exact"])
  n137(["math/realinf"])
  n191(["compat/ortools/base"])
  n196(["compat/ortools/routing"])
  n199(["sparse/exact"])
  n223(["logic/sat"])
  n227(["simplex"])
  n157 --> n200
  n158 --> n206
  n159 --> n210
  n159 --> n158
  n160 --> n206
  n160 --> n209
  n161 --> n160
  n162 --> n160
  n163 --> n162
  n164 --> n162
  n165 --> n164
  n166 --> n162
  n167 --> n166
  n192 --> n161
  n193 --> n163
  n194 --> n163
  n195 --> n161
  n195 --> n166
  n197 --> n167
  n198 --> n192
  n198 --> n193
  n198 --> n194
  n198 --> n195
  n198 --> n197
  n201 --> n200
  n202 --> n200
  n203 --> n200
  n204 --> n200
  n205 --> n200
  n206 --> n200
  n207 --> n201
  n207 --> n206
  n208 --> n206
  n209 --> n200
  n210 --> n200
  n210 --> n216
  n211 --> n209
  n211 --> n210
  n212 --> n210
  n217 --> n206
  n217 --> n216
  n218 --> n210
  n218 --> n217
  n218 --> n209
  n219 --> n218
  n220 --> n201
  n220 --> n218
  n221 --> n218
  n157 -.-> n112
  n157 -.-> n227
  n159 -.-> n112
  n160 -.-> n134
  n161 -.-> n76
  n161 -.-> n27
  n162 -.-> n223
  n163 -.-> n76
  n163 -.-> n27
  n165 -.-> n76
  n165 -.-> n27
  n167 -.-> n76
  n167 -.-> n27
  n198 -.-> n191
  n198 -.-> n196
  n200 -.-> n2
  n200 -.-> n16
  n200 -.-> n132
  n201 -.-> n78
  n201 -.-> n20
  n202 -.-> n96
  n203 -.-> n85
  n204 -.-> n127
  n205 -.-> n137
  n206 -.-> n5
  n206 -.-> n199
  n208 -.-> n107
  n212 -.-> n107
  n216 -.-> n132
  n219 -.-> n127
  n221 -.-> n107
```

## Time and finance

```mermaid
flowchart TD
  n213["calendar"]
  n214["calendar/plot"]
  n215["finance"]
  n1(["collections"])
  n3(["checksum"])
  n5(["io"])
  n12(["unicode"])
  n73(["digest"])
  n107(["plot"])
  n136(["rational"])
  n200(["tensor"])
  n216(["stats/core"])
  n214 --> n213
  n215 --> n213
  n213 -.-> n12
  n213 -.-> n136
  n213 -.-> n1
  n213 -.-> n5
  n214 -.-> n107
  n215 -.-> n73
  n215 -.-> n3
  n215 -.-> n216
  n215 -.-> n200
```

## Logic and solvers

```mermaid
flowchart TD
  n222["logic/rewrite"]
  n223["logic/sat"]
  n224["logic"]
  n225["bdd"]
  n226["fd"]
  n227["simplex"]
  n1(["collections"])
  n2(["binary"])
  n7(["random"])
  n36(["dot"])
  n73(["digest"])
  n136(["rational"])
  n224 --> n225
  n224 --> n222
  n224 --> n223
  n222 -.-> n1
  n222 -.-> n73
  n223 -.-> n1
  n223 -.-> n7
  n224 -.-> n2
  n224 -.-> n36
  n225 -.-> n1
  n226 -.-> n1
  n227 -.-> n1
  n227 -.-> n136
```

## Machine learning and NLP

```mermaid
flowchart TD
  n228["nn"]
  n229["nn/onnx"]
  n230["nn/llm"]
  n231["nn/whisper"]
  n232["ml"]
  n233["ml/io"]
  n234["ml/relation"]
  n235["ml/plot"]
  n271["nlp"]
  n272["nlp/tokenizers"]
  n273["nlp/morph"]
  n274["nlp/speech"]
  n275["nlp/draw"]
  n276["nlp/relation"]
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
  n201(["tensor/io"])
  n209(["autograd"])
  n210(["fft"])
  n217(["stats/multivar"])
  n229 --> n228
  n230 --> n228
  n230 --> n272
  n231 --> n274
  n231 --> n230
  n233 --> n232
  n234 --> n232
  n235 --> n232
  n272 --> n271
  n273 --> n271
  n274 --> n271
  n275 --> n272
  n275 --> n274
  n276 --> n273
  n276 --> n274
  n228 -.-> n201
  n228 -.-> n209
  n229 -.-> n27
  n232 -.-> n217
  n233 -.-> n43
  n233 -.-> n201
  n234 -.-> n127
  n235 -.-> n107
  n271 -.-> n6
  n271 -.-> n7
  n271 -.-> n41
  n271 -.-> n20
  n271 -.-> n16
  n272 -.-> n13
  n272 -.-> n27
  n273 -.-> n13
  n273 -.-> n76
  n274 -.-> n43
  n274 -.-> n85
  n274 -.-> n210
  n275 -.-> n106
  n276 -.-> n127
```

## Compiler and languages

```mermaid
flowchart TD
  n236["compiler"]
  n237["binfmt"]
  n238["binfmt/obj"]
  n239["x64"]
  n240["aarch64"]
  n241["native"]
  n242["link"]
  n243["language/c"]
  n244["language/cpp"]
  n245["language/haskell"]
  n246["language/prolog"]
  n247["language/scheme"]
  n248["language/lisp"]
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
  n225(["bdd"])
  n226(["fd"])
  n227(["simplex"])
  n238 --> n237
  n241 --> n239
  n241 --> n240
  n241 --> n237
  n242 --> n240
  n242 --> n237
  n244 --> n243
  n245 --> n244
  n236 -.-> n12
  n236 -.-> n1
  n237 -.-> n2
  n237 -.-> n12
  n237 -.-> n73
  n238 -.-> n76
  n238 -.-> n20
  n239 -.-> n2
  n240 -.-> n0
  n242 -.-> n1
  n243 -.-> n1
  n243 -.-> n5
  n243 -.-> n12
  n245 -.-> n4
  n245 -.-> n136
  n246 -.-> n2
  n246 -.-> n225
  n246 -.-> n227
  n246 -.-> n226
  n246 -.-> n4
  n247 -.-> n2
  n247 -.-> n132
  n247 -.-> n25
  n248 -.-> n132
  n248 -.-> n225
  n248 -.-> n5
  n248 -.-> n25
```

## Foreign interfaces

```mermaid
flowchart TD
  n249["ffi/model"]
  n250["ffi/marshal"]
  n251["ffi/runtime"]
  n252["ffi/win32/common"]
  n253["ffi/win32/model"]
  n254["ffi/win32/mock"]
  n255["sdl"]
  n256["ffi/win32/sdldriver"]
  n257["ffi/win32/native"]
  n0(["basis"])
  n2(["binary"])
  n12(["unicode"])
  n20(["json"])
  n243(["language/c"])
  n251 --> n250
  n253 --> n252
  n254 --> n253
  n255 --> n251
  n256 --> n252
  n256 --> n255
  n257 --> n251
  n257 --> n252
  n249 -.-> n20
  n249 -.-> n243
  n250 -.-> n12
  n250 -.-> n2
  n252 -.-> n0
  n253 -.-> n12
```

---

<sub>Generated by runedoc; do not edit.</sub>
