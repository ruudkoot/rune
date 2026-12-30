# What depends on what

[Libraries](README.md)

In each area diagram, a square node is a library in that area (named as `rune --library NAME` takes it)
and a rounded node is a direct dependency in another area. A solid arrow points to a dependency
in the same area, and a dashed arrow points to a dependency in another area.

Every library other than `basis` implicitly depends on `basis`. An arrow that a path of other arrows already implies is left out, so that what
is left is the shape of the libraries rather than a wall of lines: the 1883 requirements between the 258 libraries become 603 arrows, leaving libraries with no other dependencies pointing directly to `basis`.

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
  a7["Concurrency<br>(8)"]
  a8["Networking and protocols<br>(12)"]
  a9["Cryptography and digests<br>(3)"]
  a10["Compression and archives<br>(7)"]
  a11["Audio and MIDI<br>(6)"]
  a12["Graphics<br>(27)"]
  a13["Science and engineering<br>(19)"]
  a14["Geospatial and GIS<br>(8)"]
  a15["Databases<br>(4)"]
  a16["Numerical computing and statistics<br>(18)"]
  a17["Time and finance<br>(3)"]
  a18["Logic and solvers<br>(5)"]
  a19["Machine learning and NLP<br>(14)"]
  a20["Compiler and languages<br>(13)"]
  a21["Foreign interfaces<br>(9)"]
  a11 -- 1 --> a9
  a11 -- 1 --> a5
  a11 -- 6 --> a1
  a11 -- 2 --> a2
  a11 -- 2 --> a4
  a11 -- 1 --> a6
  a20 -- 1 --> a10
  a20 -- 1 --> a9
  a20 -- 3 --> a5
  a20 -- 11 --> a1
  a20 -- 4 --> a18
  a20 -- 3 --> a2
  a20 -- 3 --> a4
  a20 -- 1 --> a0
  a10 -- 3 --> a9
  a10 -- 3 --> a1
  a10 -- 2 --> a2
  a10 -- 5 --> a4
  a10 -- 1 --> a17
  a7 -- 2 --> a0
  a9 -- 1 --> a5
  a9 -- 1 --> a1
  a9 -- 1 --> a0
  a9 -- 1 --> a6
  a5 -- 2 --> a10
  a5 -- 11 --> a1
  a5 -- 6 --> a12
  a5 -- 2 --> a2
  a5 -- 1 --> a16
  a5 -- 8 --> a4
  a5 -- 4 --> a17
  a5 -- 8 --> a6
  a1 -- 2 --> a4
  a1 -- 3 --> a0
  a15 -- 3 --> a5
  a15 -- 1 --> a1
  a15 -- 1 --> a2
  a15 -- 2 --> a4
  a15 -- 1 --> a17
  a15 -- 4 --> a6
  a21 -- 1 --> a20
  a21 -- 1 --> a5
  a21 -- 1 --> a1
  a21 -- 2 --> a4
  a21 -- 1 --> a0
  a14 -- 1 --> a10
  a14 -- 2 --> a5
  a14 -- 2 --> a1
  a14 -- 1 --> a15
  a14 -- 3 --> a12
  a14 -- 2 --> a2
  a14 -- 1 --> a8
  a14 -- 1 --> a4
  a14 -- 1 --> a6
  a12 -- 4 --> a10
  a12 -- 1 --> a9
  a12 -- 3 --> a5
  a12 -- 11 --> a1
  a12 -- 5 --> a2
  a12 -- 3 --> a16
  a12 -- 3 --> a4
  a12 -- 1 --> a0
  a12 -- 4 --> a6
  a18 -- 1 --> a9
  a18 -- 1 --> a5
  a18 -- 5 --> a1
  a18 -- 1 --> a2
  a19 -- 1 --> a11
  a19 -- 1 --> a10
  a19 -- 3 --> a5
  a19 -- 1 --> a1
  a19 -- 2 --> a15
  a19 -- 2 --> a12
  a19 -- 1 --> a2
  a19 -- 6 --> a16
  a19 -- 3 --> a4
  a19 -- 3 --> a6
  a2 -- 1 --> a10
  a2 -- 1 --> a9
  a2 -- 5 --> a1
  a2 -- 3 --> a12
  a2 -- 3 --> a18
  a2 -- 1 --> a16
  a2 -- 1 --> a4
  a2 -- 2 --> a0
  a8 -- 1 --> a11
  a8 -- 1 --> a10
  a8 -- 2 --> a9
  a8 -- 3 --> a5
  a8 -- 2 --> a1
  a8 -- 1 --> a2
  a8 -- 1 --> a0
  a8 -- 1 --> a6
  a16 -- 1 --> a11
  a16 -- 1 --> a10
  a16 -- 1 --> a5
  a16 -- 2 --> a1
  a16 -- 2 --> a15
  a16 -- 4 --> a12
  a16 -- 4 --> a2
  a16 -- 1 --> a4
  a13 -- 3 --> a10
  a13 -- 3 --> a5
  a13 -- 3 --> a1
  a13 -- 3 --> a15
  a13 -- 7 --> a12
  a13 -- 4 --> a2
  a13 -- 7 --> a16
  a13 -- 1 --> a4
  a13 -- 1 --> a17
  a13 -- 3 --> a6
  a3 -- 1 --> a5
  a3 -- 1 --> a1
  a3 -- 1 --> a2
  a3 -- 1 --> a4
  a4 -- 2 --> a5
  a4 -- 5 --> a1
  a4 -- 2 --> a0
  a17 -- 1 --> a9
  a17 -- 3 --> a1
  a17 -- 1 --> a12
  a17 -- 1 --> a2
  a17 -- 2 --> a16
  a17 -- 1 --> a4
  a6 -- 3 --> a9
  a6 -- 2 --> a5
  a6 -- 3 --> a1
  a6 -- 2 --> a12
  a6 -- 3 --> a2
  a6 -- 2 --> a8
  a6 -- 5 --> a4
  a6 -- 1 --> a17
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
  n137["math/algebra"]
  n138["math/data"]
  n139["math/nt"]
  n140["math/float"]
  n141["graph"]
  n142["graph/exact"]
  n143["graph/sparse"]
  n144["rational"]
  n145["math/realinf"]
  n146["math/poly"]
  n147["math/padic"]
  n148["math/linalg"]
  n149["math/group"]
  n150["math/nf"]
  n151["math/ncalg"]
  n152["math/rep"]
  n153["math/lie"]
  n154["math/commalg"]
  n155["math/funfield"]
  n156["math/topology"]
  n157["math/polytope"]
  n158["math/scheme"]
  n159["math/csa"]
  n160["math/curve"]
  n161["math/modform"]
  n162["math/lfun"]
  n163["math/comb"]
  n164["math/code"]
  n165["compat/pari"]
  n166["compat/pari/plot"]
  n167["compat/magma/group"]
  n168["compat/magma/alg"]
  n169["compat/magma/rep"]
  n170["compat/magma/lie"]
  n171["compat/magma/commalg"]
  n172["compat/magma/fields"]
  n173["compat/magma/geom"]
  n174["compat/magma/arith"]
  n175["compat/magma/discrete"]
  n176["compat/magma"]
  n177["sparse/exact"]
  n0(["basis"])
  n1(["collections"])
  n5(["io"])
  n16(["pretty/repl"])
  n81(["digest"])
  n84(["compress"])
  n101(["svg/draw"])
  n112(["pdf/draw"])
  n115(["plot"])
  n184(["sparse"])
  n202(["fd"])
  n203(["simplex"])
  n137 --> n144
  n137 --> n7
  n138 --> n137
  n139 --> n145
  n140 --> n137
  n141 --> n7
  n142 --> n141
  n143 --> n141
  n145 --> n137
  n146 --> n139
  n147 --> n148
  n148 --> n146
  n148 --> n177
  n149 --> n148
  n150 --> n147
  n150 --> n149
  n151 --> n148
  n152 --> n147
  n152 --> n149
  n153 --> n151
  n153 --> n152
  n154 --> n148
  n155 --> n148
  n156 --> n148
  n157 --> n141
  n157 --> n148
  n158 --> n154
  n158 --> n155
  n158 --> n157
  n159 --> n151
  n159 --> n150
  n159 --> n155
  n160 --> n154
  n160 --> n159
  n161 --> n160
  n162 --> n161
  n163 --> n142
  n163 --> n148
  n164 --> n141
  n164 --> n155
  n165 --> n138
  n165 --> n162
  n166 --> n165
  n167 --> n138
  n167 --> n149
  n168 --> n151
  n169 --> n151
  n169 --> n152
  n170 --> n153
  n171 --> n154
  n172 --> n150
  n172 --> n155
  n173 --> n138
  n173 --> n156
  n173 --> n158
  n174 --> n162
  n175 --> n152
  n175 --> n150
  n175 --> n157
  n175 --> n163
  n175 --> n164
  n176 --> n167
  n176 --> n168
  n176 --> n169
  n176 --> n170
  n176 --> n171
  n176 --> n172
  n176 --> n173
  n176 --> n174
  n176 --> n175
  n177 --> n137
  n7 -.-> n0
  n138 -.-> n5
  n138 -.-> n84
  n140 -.-> n1
  n141 -.-> n1
  n142 -.-> n203
  n142 -.-> n202
  n143 -.-> n184
  n144 -.-> n0
  n145 -.-> n1
  n145 -.-> n16
  n157 -.-> n203
  n164 -.-> n81
  n166 -.-> n115
  n166 -.-> n101
  n166 -.-> n112
  n177 -.-> n1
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
  n86(["zip"])
  n97(["color"])
  n98(["geom2d"])
  n99(["geom3d"])
  n100(["svg"])
  n104(["image"])
  n141(["graph"])
  n191(["calendar"])
  n194(["stats/core"])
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
  n22 -.-> n191
  n23 -.-> n191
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
  n28 -.-> n191
  n29 -.-> n43
  n31 -.-> n191
  n31 -.-> n194
  n32 -.-> n86
  n32 -.-> n58
  n33 -.-> n98
  n33 -.-> n104
  n33 -.-> n55
  n34 -.-> n86
  n34 -.-> n58
  n34 -.-> n59
  n35 -.-> n100
  n35 -.-> n99
  n35 -.-> n104
  n35 -.-> n55
  n36 -.-> n14
  n36 -.-> n4
  n36 -.-> n15
  n36 -.-> n97
  n37 -.-> n141
  n38 -.-> n43
  n38 -.-> n141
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
  n69(["net/addr"])
  n74(["http"])
  n81(["digest"])
  n83(["pki"])
  n97(["color"])
  n101(["svg/draw"])
  n140(["math/float"])
  n145(["math/realinf"])
  n191(["calendar"])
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
  n40 -.-> n69
  n41 -.-> n1
  n41 -.-> n12
  n43 -.-> n13
  n43 -.-> n14
  n47 -.-> n7
  n47 -.-> n20
  n52 -.-> n81
  n53 -.-> n15
  n53 -.-> n97
  n53 -.-> n4
  n53 -.-> n5
  n56 -.-> n101
  n57 -.-> n140
  n57 -.-> n145
  n58 -.-> n83
  n59 -.-> n81
  n59 -.-> n191
  n59 -.-> n26
  n60 -.-> n74
```

## Concurrency

```mermaid
flowchart TD
  n61["concurrent/lock"]
  n62["concurrent/channel"]
  n63["concurrent/task"]
  n64["concurrent/sync"]
  n65["concurrent/scope"]
  n66["concurrent/actor"]
  n67["concurrent/polyml"]
  n68["concurrent/stm"]
  n0(["basis"])
  n62 --> n61
  n63 --> n61
  n64 --> n61
  n65 --> n61
  n67 --> n64
  n68 --> n61
  n61 -.-> n0
  n66 -.-> n0
```

## Networking and protocols

```mermaid
flowchart TD
  n69["net/addr"]
  n70["net"]
  n71["net/sim"]
  n72["tls"]
  n73["quic"]
  n74["http"]
  n75["zmtp"]
  n76["jsonrpc"]
  n77["lsp"]
  n78["dap"]
  n79["jupyter"]
  n80["midi/net"]
  n0(["basis"])
  n1(["collections"])
  n2(["binary"])
  n7(["random"])
  n20(["json"])
  n40(["uri"])
  n82(["crypto"])
  n83(["pki"])
  n84(["compress"])
  n96(["midi"])
  n70 --> n69
  n71 --> n70
  n72 --> n70
  n73 --> n72
  n74 --> n73
  n75 --> n70
  n77 --> n76
  n78 --> n76
  n79 --> n75
  n80 --> n70
  n69 -.-> n0
  n70 -.-> n1
  n71 -.-> n7
  n72 -.-> n83
  n74 -.-> n20
  n74 -.-> n84
  n75 -.-> n2
  n76 -.-> n20
  n77 -.-> n40
  n79 -.-> n20
  n79 -.-> n82
  n80 -.-> n96
```

## Cryptography and digests

```mermaid
flowchart TD
  n81["digest"]
  n82["crypto"]
  n83["pki"]
  n0(["basis"])
  n2(["binary"])
  n28(["asn1"])
  n40(["uri"])
  n82 --> n81
  n83 --> n82
  n81 -.-> n0
  n82 -.-> n2
  n83 -.-> n40
  n83 -.-> n28
```

## Compression and archives

```mermaid
flowchart TD
  n84["compress"]
  n85["archive"]
  n86["zip"]
  n87["arj"]
  n88["lha"]
  n89["7z"]
  n90["tar"]
  n1(["collections"])
  n2(["binary"])
  n3(["checksum"])
  n7(["random"])
  n13(["encoding"])
  n15(["pretty"])
  n81(["digest"])
  n82(["crypto"])
  n191(["calendar"])
  n86 --> n84
  n86 --> n85
  n87 --> n84
  n87 --> n85
  n88 --> n84
  n88 --> n85
  n89 --> n84
  n89 --> n85
  n90 --> n84
  n90 --> n85
  n84 -.-> n2
  n84 -.-> n1
  n84 -.-> n81
  n84 -.-> n3
  n85 -.-> n191
  n85 -.-> n15
  n86 -.-> n13
  n86 -.-> n7
  n86 -.-> n82
  n87 -.-> n13
  n88 -.-> n13
  n89 -.-> n13
  n89 -.-> n7
  n89 -.-> n82
```

## Audio and MIDI

```mermaid
flowchart TD
  n91["riff"]
  n92["ogg"]
  n93["audio"]
  n94["wav"]
  n95["flac"]
  n96["midi"]
  n2(["binary"])
  n3(["checksum"])
  n5(["io"])
  n12(["unicode"])
  n13(["encoding"])
  n20(["json"])
  n43(["xml"])
  n81(["digest"])
  n140(["math/float"])
  n144(["rational"])
  n94 --> n91
  n94 --> n93
  n95 --> n92
  n95 --> n93
  n96 --> n91
  n91 -.-> n2
  n91 -.-> n13
  n92 -.-> n2
  n92 -.-> n12
  n92 -.-> n3
  n93 -.-> n2
  n93 -.-> n140
  n94 -.-> n5
  n95 -.-> n5
  n95 -.-> n81
  n96 -.-> n20
  n96 -.-> n43
  n96 -.-> n144
```

## Graphics

```mermaid
flowchart TD
  n97["color"]
  n98["geom2d"]
  n99["geom3d"]
  n100["svg"]
  n101["svg/draw"]
  n102["icc"]
  n103["exif"]
  n104["image"]
  n105["png"]
  n106["jpeg"]
  n107["tiff"]
  n108["opentype"]
  n109["font"]
  n110["draw"]
  n111["pdf"]
  n112["pdf/draw"]
  n113["pdf/xmp"]
  n114["viz"]
  n115["plot"]
  n116["graphviz"]
  n117["dot/viz"]
  n118["graphio/viz"]
  n120["mesh"]
  n121["mesh/csg"]
  n122["mesh/geom"]
  n123["mesh/io"]
  n124["mesh/draw"]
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
  n81(["digest"])
  n84(["compress"])
  n86(["zip"])
  n141(["graph"])
  n144(["rational"])
  n184(["sparse"])
  n194(["stats/core"])
  n99 --> n98
  n100 --> n98
  n101 --> n105
  n101 --> n110
  n101 --> n100
  n102 --> n97
  n104 --> n102
  n105 --> n103
  n105 --> n104
  n106 --> n103
  n106 --> n104
  n107 --> n106
  n108 --> n98
  n109 --> n108
  n109 --> n104
  n110 --> n99
  n110 --> n109
  n111 --> n107
  n111 --> n108
  n112 --> n110
  n112 --> n111
  n113 --> n111
  n114 --> n110
  n115 --> n114
  n116 --> n114
  n117 --> n116
  n118 --> n116
  n120 --> n99
  n121 --> n120
  n122 --> n120
  n123 --> n105
  n123 --> n106
  n123 --> n122
  n124 --> n114
  n124 --> n122
  n97 -.-> n12
  n97 -.-> n1
  n98 -.-> n0
  n100 -.-> n84
  n100 -.-> n44
  n102 -.-> n2
  n102 -.-> n81
  n102 -.-> n13
  n103 -.-> n2
  n103 -.-> n1
  n105 -.-> n84
  n105 -.-> n5
  n106 -.-> n5
  n107 -.-> n84
  n108 -.-> n2
  n108 -.-> n1
  n108 -.-> n13
  n109 -.-> n3
  n109 -.-> n5
  n111 -.-> n43
  n113 -.-> n59
  n114 -.-> n7
  n115 -.-> n194
  n116 -.-> n184
  n116 -.-> n141
  n117 -.-> n37
  n118 -.-> n38
  n120 -.-> n1
  n120 -.-> n7
  n121 -.-> n144
  n122 -.-> n184
  n122 -.-> n141
  n123 -.-> n86
  n123 -.-> n20
  n123 -.-> n43
```

## Science and engineering

```mermaid
flowchart TD
  n119["chem/draw"]
  n234["astro"]
  n235["astro/io"]
  n236["astro/ephem"]
  n237["astro/healpix"]
  n238["astro/plot"]
  n239["astro/relation"]
  n240["bio"]
  n241["bio/io"]
  n242["bio/plot"]
  n243["bio/graph"]
  n244["bio/relation"]
  n245["chem"]
  n246["chem/io"]
  n253["units"]
  n254["units/tensor"]
  n255["units/realinf"]
  n256["units/relation"]
  n257["units/plot"]
  n3(["checksum"])
  n4(["source"])
  n6(["suffix"])
  n16(["pretty/repl"])
  n20(["json"])
  n43(["xml"])
  n84(["compress"])
  n99(["geom3d"])
  n101(["svg/draw"])
  n114(["viz"])
  n115(["plot"])
  n120(["mesh"])
  n135(["relation"])
  n141(["graph"])
  n145(["math/realinf"])
  n148(["math/linalg"])
  n178(["tensor"])
  n187(["autograd"])
  n188(["fft"])
  n191(["calendar"])
  n194(["stats/core"])
  n119 --> n246
  n234 --> n253
  n235 --> n234
  n236 --> n234
  n237 --> n235
  n238 --> n236
  n238 --> n237
  n239 --> n235
  n241 --> n240
  n242 --> n241
  n243 --> n241
  n244 --> n241
  n245 --> n253
  n246 --> n245
  n254 --> n253
  n255 --> n253
  n256 --> n253
  n257 --> n253
  n119 -.-> n101
  n119 -.-> n114
  n234 -.-> n99
  n234 -.-> n194
  n234 -.-> n178
  n235 -.-> n84
  n235 -.-> n20
  n235 -.-> n43
  n237 -.-> n188
  n238 -.-> n115
  n239 -.-> n135
  n240 -.-> n194
  n240 -.-> n178
  n240 -.-> n6
  n241 -.-> n84
  n241 -.-> n20
  n241 -.-> n43
  n242 -.-> n115
  n243 -.-> n141
  n244 -.-> n135
  n245 -.-> n3
  n245 -.-> n148
  n245 -.-> n178
  n245 -.-> n141
  n245 -.-> n120
  n246 -.-> n84
  n246 -.-> n20
  n246 -.-> n43
  n253 -.-> n16
  n253 -.-> n4
  n253 -.-> n191
  n254 -.-> n187
  n255 -.-> n145
  n256 -.-> n135
  n257 -.-> n115
```

## Geospatial and GIS

```mermaid
flowchart TD
  n125["gis"]
  n126["gis/io"]
  n127["gis/sqlite"]
  n128["gis/raster"]
  n129["gis/viz"]
  n130["gis/geoip"]
  n131["gis/network"]
  n132["gis/network/io"]
  n2(["binary"])
  n5(["io"])
  n16(["pretty/repl"])
  n20(["json"])
  n27(["protobuf"])
  n43(["xml"])
  n69(["net/addr"])
  n86(["zip"])
  n98(["geom2d"])
  n107(["tiff"])
  n114(["viz"])
  n133(["sqlite"])
  n140(["math/float"])
  n141(["graph"])
  n126 --> n125
  n127 --> n125
  n128 --> n125
  n129 --> n125
  n130 --> n125
  n131 --> n125
  n132 --> n126
  n132 --> n131
  n125 -.-> n2
  n125 -.-> n16
  n125 -.-> n98
  n125 -.-> n140
  n126 -.-> n20
  n126 -.-> n43
  n126 -.-> n86
  n126 -.-> n27
  n127 -.-> n133
  n128 -.-> n107
  n129 -.-> n114
  n130 -.-> n69
  n130 -.-> n5
  n131 -.-> n141
```

## Databases

```mermaid
flowchart TD
  n133["sqlite"]
  n134["rdf/sqlite"]
  n135["relation"]
  n136["cube"]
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
  n191(["calendar"])
  n134 --> n133
  n135 --> n133
  n136 --> n135
  n133 -.-> n13
  n133 -.-> n20
  n133 -.-> n191
  n133 -.-> n7
  n133 -.-> n41
  n133 -.-> n40
  n134 -.-> n59
  n135 -.-> n16
  n135 -.-> n26
  n135 -.-> n3
  n136 -.-> n43
  n136 -.-> n31
```

## Numerical computing and statistics

```mermaid
flowchart TD
  n178["tensor"]
  n179["tensor/io"]
  n180["tensor/image"]
  n181["tensor/audio"]
  n182["tensor/relation"]
  n183["tensor/realinf"]
  n184["sparse"]
  n185["sparse/io"]
  n186["sparse/plot"]
  n187["autograd"]
  n188["fft"]
  n189["fft/autograd"]
  n190["fft/plot"]
  n194["stats/core"]
  n195["stats"]
  n196["stats/relation"]
  n197["stats/io"]
  n198["stats/plot"]
  n2(["binary"])
  n5(["io"])
  n16(["pretty/repl"])
  n20(["json"])
  n86(["zip"])
  n93(["audio"])
  n104(["image"])
  n115(["plot"])
  n135(["relation"])
  n140(["math/float"])
  n145(["math/realinf"])
  n177(["sparse/exact"])
  n179 --> n178
  n180 --> n178
  n181 --> n178
  n182 --> n178
  n183 --> n178
  n184 --> n178
  n185 --> n179
  n185 --> n184
  n186 --> n184
  n187 --> n178
  n188 --> n178
  n188 --> n194
  n189 --> n187
  n189 --> n188
  n190 --> n188
  n195 --> n184
  n195 --> n188
  n195 --> n187
  n196 --> n195
  n197 --> n179
  n197 --> n195
  n198 --> n195
  n178 -.-> n2
  n178 -.-> n16
  n178 -.-> n140
  n179 -.-> n86
  n179 -.-> n20
  n180 -.-> n104
  n181 -.-> n93
  n182 -.-> n135
  n183 -.-> n145
  n184 -.-> n5
  n184 -.-> n177
  n186 -.-> n115
  n190 -.-> n115
  n194 -.-> n140
  n196 -.-> n135
  n198 -.-> n115
```

## Time and finance

```mermaid
flowchart TD
  n191["calendar"]
  n192["calendar/plot"]
  n193["finance"]
  n1(["collections"])
  n3(["checksum"])
  n5(["io"])
  n12(["unicode"])
  n81(["digest"])
  n115(["plot"])
  n144(["rational"])
  n178(["tensor"])
  n194(["stats/core"])
  n192 --> n191
  n193 --> n191
  n191 -.-> n12
  n191 -.-> n144
  n191 -.-> n1
  n191 -.-> n5
  n192 -.-> n115
  n193 -.-> n81
  n193 -.-> n3
  n193 -.-> n194
  n193 -.-> n178
```

## Logic and solvers

```mermaid
flowchart TD
  n199["logic/rewrite"]
  n200["logic"]
  n201["bdd"]
  n202["fd"]
  n203["simplex"]
  n1(["collections"])
  n2(["binary"])
  n36(["dot"])
  n81(["digest"])
  n144(["rational"])
  n200 --> n201
  n200 --> n199
  n199 -.-> n1
  n199 -.-> n81
  n200 -.-> n2
  n200 -.-> n36
  n201 -.-> n1
  n202 -.-> n1
  n203 -.-> n1
  n203 -.-> n144
```

## Machine learning and NLP

```mermaid
flowchart TD
  n204["nn"]
  n205["nn/onnx"]
  n206["nn/llm"]
  n207["nn/whisper"]
  n208["ml"]
  n209["ml/io"]
  n210["ml/relation"]
  n211["ml/plot"]
  n247["nlp"]
  n248["nlp/tokenizers"]
  n249["nlp/morph"]
  n250["nlp/speech"]
  n251["nlp/draw"]
  n252["nlp/relation"]
  n6(["suffix"])
  n7(["random"])
  n13(["encoding"])
  n16(["pretty/repl"])
  n20(["json"])
  n27(["protobuf"])
  n41(["regex"])
  n43(["xml"])
  n84(["compress"])
  n93(["audio"])
  n114(["viz"])
  n115(["plot"])
  n135(["relation"])
  n179(["tensor/io"])
  n184(["sparse"])
  n187(["autograd"])
  n188(["fft"])
  n194(["stats/core"])
  n205 --> n204
  n206 --> n204
  n206 --> n248
  n207 --> n250
  n207 --> n206
  n209 --> n208
  n210 --> n208
  n211 --> n208
  n248 --> n247
  n249 --> n247
  n250 --> n247
  n251 --> n248
  n251 --> n250
  n252 --> n249
  n252 --> n250
  n204 -.-> n179
  n204 -.-> n187
  n205 -.-> n27
  n208 -.-> n184
  n208 -.-> n194
  n209 -.-> n43
  n209 -.-> n179
  n210 -.-> n135
  n211 -.-> n115
  n247 -.-> n6
  n247 -.-> n7
  n247 -.-> n41
  n247 -.-> n20
  n247 -.-> n16
  n248 -.-> n13
  n248 -.-> n27
  n249 -.-> n13
  n249 -.-> n84
  n250 -.-> n43
  n250 -.-> n93
  n250 -.-> n188
  n251 -.-> n114
  n252 -.-> n135
```

## Compiler and languages

```mermaid
flowchart TD
  n212["compiler"]
  n213["binfmt"]
  n214["binfmt/obj"]
  n215["x64"]
  n216["aarch64"]
  n217["native"]
  n218["link"]
  n219["language/c"]
  n220["language/cpp"]
  n221["language/haskell"]
  n222["language/prolog"]
  n223["language/scheme"]
  n224["language/lisp"]
  n0(["basis"])
  n1(["collections"])
  n2(["binary"])
  n4(["source"])
  n5(["io"])
  n12(["unicode"])
  n20(["json"])
  n25(["sexpr"])
  n81(["digest"])
  n84(["compress"])
  n140(["math/float"])
  n144(["rational"])
  n201(["bdd"])
  n202(["fd"])
  n203(["simplex"])
  n214 --> n213
  n217 --> n215
  n217 --> n216
  n217 --> n213
  n218 --> n216
  n218 --> n213
  n220 --> n219
  n221 --> n220
  n212 -.-> n12
  n212 -.-> n1
  n213 -.-> n2
  n213 -.-> n12
  n213 -.-> n81
  n214 -.-> n84
  n214 -.-> n20
  n215 -.-> n2
  n216 -.-> n0
  n218 -.-> n1
  n219 -.-> n1
  n219 -.-> n5
  n219 -.-> n12
  n221 -.-> n4
  n221 -.-> n144
  n222 -.-> n2
  n222 -.-> n201
  n222 -.-> n203
  n222 -.-> n202
  n222 -.-> n4
  n223 -.-> n2
  n223 -.-> n140
  n223 -.-> n25
  n224 -.-> n140
  n224 -.-> n201
  n224 -.-> n5
  n224 -.-> n25
```

## Foreign interfaces

```mermaid
flowchart TD
  n225["ffi/model"]
  n226["ffi/marshal"]
  n227["ffi/runtime"]
  n228["ffi/win32/common"]
  n229["ffi/win32/model"]
  n230["ffi/win32/mock"]
  n231["sdl"]
  n232["ffi/win32/sdldriver"]
  n233["ffi/win32/native"]
  n0(["basis"])
  n2(["binary"])
  n12(["unicode"])
  n20(["json"])
  n219(["language/c"])
  n227 --> n226
  n229 --> n228
  n230 --> n229
  n231 --> n227
  n232 --> n228
  n232 --> n231
  n233 --> n227
  n233 --> n228
  n225 -.-> n20
  n225 -.-> n219
  n226 -.-> n12
  n226 -.-> n2
  n228 -.-> n0
  n229 -.-> n12
```

---

<sub>Generated by runedoc; do not edit.</sub>
