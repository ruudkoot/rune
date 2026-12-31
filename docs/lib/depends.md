# What depends on what

[Libraries](README.md)

In each area diagram, a square node is a library in that area (named as `rune --library NAME` takes it)
and a rounded node is a direct dependency in another area. A solid arrow points to a dependency
in the same area, and a dashed arrow points to a dependency in another area.

Every library other than `basis` implicitly depends on `basis`. An arrow that a path of other arrows already implies is left out, so that what
is left is the shape of the libraries rather than a wall of lines: the 2035 requirements between the 267 libraries become 630 arrows, leaving libraries with no other dependencies pointing directly to `basis`.

## The areas

How the areas rest on each other; each node shows an area and how many libraries it has, and
the number on an arrow is how many reduced cross-area dependencies lead from the one to the other.

```mermaid
flowchart LR
  a0["The Basis Library<br>(1)"]
  a1["Data structures, binary, and I/O<br>(6)"]
  a2["Mathematics<br>(53)"]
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
  a15["Numerical computing and statistics<br>(24)"]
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
  a18 -- 5 --> a15
  a18 -- 3 --> a4
  a18 -- 3 --> a6
  a2 -- 1 --> a9
  a2 -- 1 --> a8
  a2 -- 5 --> a1
  a2 -- 3 --> a11
  a2 -- 3 --> a17
  a2 -- 9 --> a15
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
  a15 -- 2 --> a9
  a15 -- 1 --> a5
  a15 -- 2 --> a1
  a15 -- 2 --> a14
  a15 -- 6 --> a11
  a15 -- 1 --> a17
  a15 -- 5 --> a2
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
  n162["compat/pari"]
  n163["compat/pari/plot"]
  n164["compat/magma/group"]
  n165["compat/magma/alg"]
  n166["compat/magma/rep"]
  n167["compat/magma/lie"]
  n168["compat/magma/commalg"]
  n169["compat/magma/fields"]
  n170["compat/magma/geom"]
  n171["compat/magma/arith"]
  n172["compat/magma/discrete"]
  n173["compat/magma"]
  n174["compat/nag/base"]
  n175["compat/nag/core"]
  n176["compat/nag/linalg"]
  n177["compat/nag/sparsefft"]
  n178["compat/nag/interp"]
  n179["compat/nag/diffeq"]
  n180["compat/nag/pde"]
  n181["compat/nag/opt"]
  n182["compat/nag/stats"]
  n183["compat/nag/finance"]
  n184["compat/nag"]
  n185["sparse/exact"]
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
  n161(["math/opt/io"])
  n186(["tensor"])
  n192(["sparse"])
  n196(["fft"])
  n199(["calendar"])
  n201(["finance"])
  n204(["stats"])
  n211(["fd"])
  n212(["simplex"])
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
  n140 --> n185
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
  n162 --> n130
  n162 --> n154
  n163 --> n162
  n164 --> n130
  n164 --> n141
  n165 --> n143
  n166 --> n143
  n166 --> n144
  n167 --> n145
  n168 --> n146
  n169 --> n142
  n169 --> n147
  n170 --> n130
  n170 --> n148
  n170 --> n150
  n171 --> n154
  n172 --> n144
  n172 --> n142
  n172 --> n149
  n172 --> n155
  n172 --> n156
  n173 --> n164
  n173 --> n165
  n173 --> n166
  n173 --> n167
  n173 --> n168
  n173 --> n169
  n173 --> n170
  n173 --> n171
  n173 --> n172
  n174 --> n132
  n175 --> n132
  n184 --> n174
  n184 --> n175
  n184 --> n176
  n184 --> n177
  n184 --> n178
  n184 --> n179
  n184 --> n180
  n184 --> n181
  n184 --> n182
  n184 --> n183
  n185 --> n129
  n7 -.-> n0
  n130 -.-> n5
  n130 -.-> n76
  n132 -.-> n1
  n133 -.-> n1
  n134 -.-> n212
  n134 -.-> n211
  n135 -.-> n192
  n136 -.-> n0
  n137 -.-> n1
  n137 -.-> n16
  n149 -.-> n212
  n156 -.-> n73
  n163 -.-> n107
  n163 -.-> n93
  n163 -.-> n104
  n174 -.-> n199
  n176 -.-> n186
  n177 -.-> n192
  n177 -.-> n196
  n178 -.-> n157
  n179 -.-> n158
  n180 -.-> n159
  n181 -.-> n161
  n182 -.-> n204
  n183 -.-> n201
  n185 -.-> n1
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
  n199(["calendar"])
  n202(["stats/core"])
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
  n22 -.-> n199
  n23 -.-> n199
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
  n28 -.-> n199
  n29 -.-> n43
  n31 -.-> n199
  n31 -.-> n202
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
  n199(["calendar"])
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
  n59 -.-> n199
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
  n199(["calendar"])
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
  n77 -.-> n199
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
  n192(["sparse"])
  n202(["stats/core"])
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
  n107 -.-> n202
  n108 -.-> n192
  n108 -.-> n133
  n109 -.-> n37
  n110 -.-> n38
  n112 -.-> n1
  n112 -.-> n7
  n113 -.-> n136
  n114 -.-> n192
  n114 -.-> n133
  n115 -.-> n78
  n115 -.-> n20
  n115 -.-> n43
```

## Science and engineering

```mermaid
flowchart TD
  n111["chem/draw"]
  n243["astro"]
  n244["astro/io"]
  n245["astro/ephem"]
  n246["astro/healpix"]
  n247["astro/plot"]
  n248["astro/relation"]
  n249["bio"]
  n250["bio/io"]
  n251["bio/plot"]
  n252["bio/graph"]
  n253["bio/relation"]
  n254["chem"]
  n255["chem/io"]
  n262["units"]
  n263["units/tensor"]
  n264["units/realinf"]
  n265["units/relation"]
  n266["units/plot"]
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
  n186(["tensor"])
  n195(["autograd"])
  n196(["fft"])
  n199(["calendar"])
  n202(["stats/core"])
  n111 --> n255
  n243 --> n262
  n244 --> n243
  n245 --> n243
  n246 --> n244
  n247 --> n245
  n247 --> n246
  n248 --> n244
  n250 --> n249
  n251 --> n250
  n252 --> n250
  n253 --> n250
  n254 --> n262
  n255 --> n254
  n263 --> n262
  n264 --> n262
  n265 --> n262
  n266 --> n262
  n111 -.-> n93
  n111 -.-> n106
  n243 -.-> n91
  n243 -.-> n202
  n243 -.-> n186
  n244 -.-> n76
  n244 -.-> n20
  n244 -.-> n43
  n246 -.-> n196
  n247 -.-> n107
  n248 -.-> n127
  n249 -.-> n202
  n249 -.-> n186
  n249 -.-> n6
  n250 -.-> n76
  n250 -.-> n20
  n250 -.-> n43
  n251 -.-> n107
  n252 -.-> n133
  n253 -.-> n127
  n254 -.-> n3
  n254 -.-> n140
  n254 -.-> n186
  n254 -.-> n133
  n254 -.-> n112
  n255 -.-> n76
  n255 -.-> n20
  n255 -.-> n43
  n262 -.-> n16
  n262 -.-> n4
  n262 -.-> n199
  n263 -.-> n195
  n264 -.-> n137
  n265 -.-> n127
  n266 -.-> n107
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
  n199(["calendar"])
  n126 --> n125
  n127 --> n125
  n128 --> n127
  n125 -.-> n13
  n125 -.-> n20
  n125 -.-> n199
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
  n186["tensor"]
  n187["tensor/io"]
  n188["tensor/image"]
  n189["tensor/audio"]
  n190["tensor/relation"]
  n191["tensor/realinf"]
  n192["sparse"]
  n193["sparse/io"]
  n194["sparse/plot"]
  n195["autograd"]
  n196["fft"]
  n197["fft/autograd"]
  n198["fft/plot"]
  n202["stats/core"]
  n203["stats/multivar"]
  n204["stats"]
  n205["stats/relation"]
  n206["stats/io"]
  n207["stats/plot"]
  n2(["binary"])
  n5(["io"])
  n16(["pretty/repl"])
  n20(["json"])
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
  n185(["sparse/exact"])
  n212(["simplex"])
  n157 --> n186
  n158 --> n192
  n159 --> n196
  n159 --> n158
  n160 --> n192
  n160 --> n195
  n161 --> n160
  n187 --> n186
  n188 --> n186
  n189 --> n186
  n190 --> n186
  n191 --> n186
  n192 --> n186
  n193 --> n187
  n193 --> n192
  n194 --> n192
  n195 --> n186
  n196 --> n186
  n196 --> n202
  n197 --> n195
  n197 --> n196
  n198 --> n196
  n203 --> n192
  n203 --> n202
  n204 --> n196
  n204 --> n203
  n204 --> n195
  n205 --> n204
  n206 --> n187
  n206 --> n204
  n207 --> n204
  n157 -.-> n112
  n157 -.-> n212
  n159 -.-> n112
  n160 -.-> n134
  n161 -.-> n76
  n186 -.-> n2
  n186 -.-> n16
  n186 -.-> n132
  n187 -.-> n78
  n187 -.-> n20
  n188 -.-> n96
  n189 -.-> n85
  n190 -.-> n127
  n191 -.-> n137
  n192 -.-> n5
  n192 -.-> n185
  n194 -.-> n107
  n198 -.-> n107
  n202 -.-> n132
  n205 -.-> n127
  n207 -.-> n107
```

## Time and finance

```mermaid
flowchart TD
  n199["calendar"]
  n200["calendar/plot"]
  n201["finance"]
  n1(["collections"])
  n3(["checksum"])
  n5(["io"])
  n12(["unicode"])
  n73(["digest"])
  n107(["plot"])
  n136(["rational"])
  n186(["tensor"])
  n202(["stats/core"])
  n200 --> n199
  n201 --> n199
  n199 -.-> n12
  n199 -.-> n136
  n199 -.-> n1
  n199 -.-> n5
  n200 -.-> n107
  n201 -.-> n73
  n201 -.-> n3
  n201 -.-> n202
  n201 -.-> n186
```

## Logic and solvers

```mermaid
flowchart TD
  n208["logic/rewrite"]
  n209["logic"]
  n210["bdd"]
  n211["fd"]
  n212["simplex"]
  n1(["collections"])
  n2(["binary"])
  n36(["dot"])
  n73(["digest"])
  n136(["rational"])
  n209 --> n210
  n209 --> n208
  n208 -.-> n1
  n208 -.-> n73
  n209 -.-> n2
  n209 -.-> n36
  n210 -.-> n1
  n211 -.-> n1
  n212 -.-> n1
  n212 -.-> n136
```

## Machine learning and NLP

```mermaid
flowchart TD
  n213["nn"]
  n214["nn/onnx"]
  n215["nn/llm"]
  n216["nn/whisper"]
  n217["ml"]
  n218["ml/io"]
  n219["ml/relation"]
  n220["ml/plot"]
  n256["nlp"]
  n257["nlp/tokenizers"]
  n258["nlp/morph"]
  n259["nlp/speech"]
  n260["nlp/draw"]
  n261["nlp/relation"]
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
  n187(["tensor/io"])
  n195(["autograd"])
  n196(["fft"])
  n203(["stats/multivar"])
  n214 --> n213
  n215 --> n213
  n215 --> n257
  n216 --> n259
  n216 --> n215
  n218 --> n217
  n219 --> n217
  n220 --> n217
  n257 --> n256
  n258 --> n256
  n259 --> n256
  n260 --> n257
  n260 --> n259
  n261 --> n258
  n261 --> n259
  n213 -.-> n187
  n213 -.-> n195
  n214 -.-> n27
  n217 -.-> n203
  n218 -.-> n43
  n218 -.-> n187
  n219 -.-> n127
  n220 -.-> n107
  n256 -.-> n6
  n256 -.-> n7
  n256 -.-> n41
  n256 -.-> n20
  n256 -.-> n16
  n257 -.-> n13
  n257 -.-> n27
  n258 -.-> n13
  n258 -.-> n76
  n259 -.-> n43
  n259 -.-> n85
  n259 -.-> n196
  n260 -.-> n106
  n261 -.-> n127
```

## Compiler and languages

```mermaid
flowchart TD
  n221["compiler"]
  n222["binfmt"]
  n223["binfmt/obj"]
  n224["x64"]
  n225["aarch64"]
  n226["native"]
  n227["link"]
  n228["language/c"]
  n229["language/cpp"]
  n230["language/haskell"]
  n231["language/prolog"]
  n232["language/scheme"]
  n233["language/lisp"]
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
  n210(["bdd"])
  n211(["fd"])
  n212(["simplex"])
  n223 --> n222
  n226 --> n224
  n226 --> n225
  n226 --> n222
  n227 --> n225
  n227 --> n222
  n229 --> n228
  n230 --> n229
  n221 -.-> n12
  n221 -.-> n1
  n222 -.-> n2
  n222 -.-> n12
  n222 -.-> n73
  n223 -.-> n76
  n223 -.-> n20
  n224 -.-> n2
  n225 -.-> n0
  n227 -.-> n1
  n228 -.-> n1
  n228 -.-> n5
  n228 -.-> n12
  n230 -.-> n4
  n230 -.-> n136
  n231 -.-> n2
  n231 -.-> n210
  n231 -.-> n212
  n231 -.-> n211
  n231 -.-> n4
  n232 -.-> n2
  n232 -.-> n132
  n232 -.-> n25
  n233 -.-> n132
  n233 -.-> n210
  n233 -.-> n5
  n233 -.-> n25
```

## Foreign interfaces

```mermaid
flowchart TD
  n234["ffi/model"]
  n235["ffi/marshal"]
  n236["ffi/runtime"]
  n237["ffi/win32/common"]
  n238["ffi/win32/model"]
  n239["ffi/win32/mock"]
  n240["sdl"]
  n241["ffi/win32/sdldriver"]
  n242["ffi/win32/native"]
  n0(["basis"])
  n2(["binary"])
  n12(["unicode"])
  n20(["json"])
  n228(["language/c"])
  n236 --> n235
  n238 --> n237
  n239 --> n238
  n240 --> n236
  n241 --> n237
  n241 --> n240
  n242 --> n236
  n242 --> n237
  n234 -.-> n20
  n234 -.-> n228
  n235 -.-> n12
  n235 -.-> n2
  n237 -.-> n0
  n238 -.-> n12
```

---

<sub>Generated by runedoc; do not edit.</sub>
