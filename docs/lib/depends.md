# What depends on what

[Libraries](README.md)

In each area diagram, a square node is a library in that area (named as `rune --library NAME` takes it)
and a rounded node is a direct dependency in another area. A solid arrow points to a dependency
in the same area, and a dashed arrow points to a dependency in another area.

Every library other than `basis` implicitly depends on `basis`. An arrow that a path of other arrows already implies is left out, so that what
is left is the shape of the libraries rather than a wall of lines: the 2103 requirements between the 290 libraries become 671 arrows, leaving libraries with no other dependencies pointing directly to `basis`.

## The areas

How the areas rest on each other; each node shows an area and how many libraries it has, and
the number on an arrow is how many reduced cross-area dependencies lead from the one to the other.

```mermaid
flowchart LR
  a0["The Basis Library<br>(1)"]
  a1["Data structures, binary, and I/O<br>(6)"]
  a2["Mathematics<br>(72)"]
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
  a16["Numerical computing and statistics<br>(19)"]
  a17["Time and finance<br>(3)"]
  a18["Logic and solvers<br>(6)"]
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
  a18 -- 6 --> a1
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
  a2 -- 5 --> a10
  a2 -- 1 --> a9
  a2 -- 4 --> a5
  a2 -- 5 --> a1
  a2 -- 5 --> a12
  a2 -- 5 --> a18
  a2 -- 11 --> a16
  a2 -- 1 --> a4
  a2 -- 2 --> a0
  a2 -- 2 --> a17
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
  n165["math/interp"]
  n166["math/diffeq"]
  n167["math/pde"]
  n168["math/opt"]
  n169["math/opt/io"]
  n170["math/cpsat"]
  n171["math/cpsat/io"]
  n172["math/routing"]
  n173["math/routing/io"]
  n174["math/combopt"]
  n175["math/combopt/io"]
  n176["compat/pari"]
  n177["compat/pari/plot"]
  n178["compat/magma/group"]
  n179["compat/magma/alg"]
  n180["compat/magma/rep"]
  n181["compat/magma/lie"]
  n182["compat/magma/commalg"]
  n183["compat/magma/fields"]
  n184["compat/magma/geom"]
  n185["compat/magma/arith"]
  n186["compat/magma/discrete"]
  n187["compat/magma"]
  n188["compat/nag/base"]
  n189["compat/nag/core"]
  n190["compat/nag/linalg"]
  n191["compat/nag/sparsefft"]
  n192["compat/nag/interp"]
  n193["compat/nag/diffeq"]
  n194["compat/nag/pde"]
  n195["compat/nag/opt"]
  n196["compat/nag/stats"]
  n197["compat/nag/finance"]
  n198["compat/nag"]
  n199["compat/ortools/base"]
  n200["compat/ortools/lp"]
  n201["compat/ortools/sat"]
  n202["compat/ortools/flatzinc"]
  n203["compat/ortools/mathopt"]
  n204["compat/ortools/routing"]
  n205["compat/ortools/combopt"]
  n206["compat/ortools"]
  n207["sparse/exact"]
  n0(["basis"])
  n1(["collections"])
  n5(["io"])
  n16(["pretty/repl"])
  n27(["protobuf"])
  n81(["digest"])
  n84(["compress"])
  n98(["geom2d"])
  n101(["svg/draw"])
  n112(["pdf/draw"])
  n115(["plot"])
  n120(["mesh"])
  n208(["tensor"])
  n214(["sparse"])
  n217(["autograd"])
  n218(["fft"])
  n221(["calendar"])
  n223(["finance"])
  n225(["stats/multivar"])
  n226(["stats"])
  n231(["logic/sat"])
  n234(["fd"])
  n235(["simplex"])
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
  n148 --> n207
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
  n167 --> n166
  n168 --> n142
  n169 --> n168
  n170 --> n168
  n171 --> n170
  n172 --> n170
  n173 --> n172
  n174 --> n170
  n175 --> n174
  n176 --> n138
  n176 --> n162
  n177 --> n176
  n178 --> n138
  n178 --> n149
  n179 --> n151
  n180 --> n151
  n180 --> n152
  n181 --> n153
  n182 --> n154
  n183 --> n150
  n183 --> n155
  n184 --> n138
  n184 --> n156
  n184 --> n158
  n185 --> n162
  n186 --> n152
  n186 --> n150
  n186 --> n157
  n186 --> n163
  n186 --> n164
  n187 --> n178
  n187 --> n179
  n187 --> n180
  n187 --> n181
  n187 --> n182
  n187 --> n183
  n187 --> n184
  n187 --> n185
  n187 --> n186
  n188 --> n140
  n189 --> n140
  n192 --> n165
  n193 --> n166
  n194 --> n167
  n195 --> n169
  n198 --> n188
  n198 --> n189
  n198 --> n190
  n198 --> n191
  n198 --> n192
  n198 --> n193
  n198 --> n194
  n198 --> n195
  n198 --> n196
  n198 --> n197
  n199 --> n168
  n200 --> n169
  n201 --> n171
  n202 --> n171
  n203 --> n169
  n203 --> n174
  n204 --> n173
  n205 --> n175
  n206 --> n199
  n206 --> n200
  n206 --> n201
  n206 --> n202
  n206 --> n203
  n206 --> n204
  n206 --> n205
  n207 --> n137
  n7 -.-> n0
  n138 -.-> n5
  n138 -.-> n84
  n140 -.-> n1
  n141 -.-> n1
  n142 -.-> n235
  n142 -.-> n234
  n143 -.-> n214
  n144 -.-> n0
  n145 -.-> n1
  n145 -.-> n16
  n157 -.-> n235
  n164 -.-> n81
  n165 -.-> n208
  n165 -.-> n120
  n165 -.-> n235
  n166 -.-> n214
  n167 -.-> n218
  n167 -.-> n98
  n168 -.-> n214
  n168 -.-> n217
  n169 -.-> n84
  n169 -.-> n27
  n170 -.-> n231
  n171 -.-> n84
  n171 -.-> n27
  n173 -.-> n84
  n173 -.-> n27
  n175 -.-> n84
  n175 -.-> n27
  n177 -.-> n115
  n177 -.-> n101
  n177 -.-> n112
  n188 -.-> n221
  n190 -.-> n208
  n191 -.-> n214
  n191 -.-> n218
  n196 -.-> n225
  n196 -.-> n226
  n197 -.-> n223
  n207 -.-> n1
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
  n221(["calendar"])
  n224(["stats/core"])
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
  n22 -.-> n221
  n23 -.-> n221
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
  n28 -.-> n221
  n29 -.-> n43
  n31 -.-> n221
  n31 -.-> n224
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
  n221(["calendar"])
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
  n59 -.-> n221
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
  n221(["calendar"])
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
  n85 -.-> n221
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
  n214(["sparse"])
  n224(["stats/core"])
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
  n115 -.-> n224
  n116 -.-> n214
  n116 -.-> n141
  n117 -.-> n37
  n118 -.-> n38
  n120 -.-> n1
  n120 -.-> n7
  n121 -.-> n144
  n122 -.-> n214
  n122 -.-> n141
  n123 -.-> n86
  n123 -.-> n20
  n123 -.-> n43
```

## Science and engineering

```mermaid
flowchart TD
  n119["chem/draw"]
  n266["astro"]
  n267["astro/io"]
  n268["astro/ephem"]
  n269["astro/healpix"]
  n270["astro/plot"]
  n271["astro/relation"]
  n272["bio"]
  n273["bio/io"]
  n274["bio/plot"]
  n275["bio/graph"]
  n276["bio/relation"]
  n277["chem"]
  n278["chem/io"]
  n285["units"]
  n286["units/tensor"]
  n287["units/realinf"]
  n288["units/relation"]
  n289["units/plot"]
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
  n208(["tensor"])
  n217(["autograd"])
  n218(["fft"])
  n221(["calendar"])
  n224(["stats/core"])
  n119 --> n278
  n266 --> n285
  n267 --> n266
  n268 --> n266
  n269 --> n267
  n270 --> n268
  n270 --> n269
  n271 --> n267
  n273 --> n272
  n274 --> n273
  n275 --> n273
  n276 --> n273
  n277 --> n285
  n278 --> n277
  n286 --> n285
  n287 --> n285
  n288 --> n285
  n289 --> n285
  n119 -.-> n101
  n119 -.-> n114
  n266 -.-> n99
  n266 -.-> n224
  n266 -.-> n208
  n267 -.-> n84
  n267 -.-> n20
  n267 -.-> n43
  n269 -.-> n218
  n270 -.-> n115
  n271 -.-> n135
  n272 -.-> n224
  n272 -.-> n208
  n272 -.-> n6
  n273 -.-> n84
  n273 -.-> n20
  n273 -.-> n43
  n274 -.-> n115
  n275 -.-> n141
  n276 -.-> n135
  n277 -.-> n3
  n277 -.-> n148
  n277 -.-> n208
  n277 -.-> n141
  n277 -.-> n120
  n278 -.-> n84
  n278 -.-> n20
  n278 -.-> n43
  n285 -.-> n16
  n285 -.-> n4
  n285 -.-> n221
  n286 -.-> n217
  n287 -.-> n145
  n288 -.-> n135
  n289 -.-> n115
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
  n221(["calendar"])
  n134 --> n133
  n135 --> n133
  n136 --> n135
  n133 -.-> n13
  n133 -.-> n20
  n133 -.-> n221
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
  n208["tensor"]
  n209["tensor/io"]
  n210["tensor/image"]
  n211["tensor/audio"]
  n212["tensor/relation"]
  n213["tensor/realinf"]
  n214["sparse"]
  n215["sparse/io"]
  n216["sparse/plot"]
  n217["autograd"]
  n218["fft"]
  n219["fft/autograd"]
  n220["fft/plot"]
  n224["stats/core"]
  n225["stats/multivar"]
  n226["stats"]
  n227["stats/relation"]
  n228["stats/io"]
  n229["stats/plot"]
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
  n207(["sparse/exact"])
  n209 --> n208
  n210 --> n208
  n211 --> n208
  n212 --> n208
  n213 --> n208
  n214 --> n208
  n215 --> n209
  n215 --> n214
  n216 --> n214
  n217 --> n208
  n218 --> n208
  n218 --> n224
  n219 --> n217
  n219 --> n218
  n220 --> n218
  n225 --> n208
  n225 --> n224
  n226 --> n214
  n226 --> n218
  n226 --> n217
  n227 --> n226
  n228 --> n209
  n228 --> n226
  n229 --> n226
  n208 -.-> n2
  n208 -.-> n16
  n208 -.-> n140
  n209 -.-> n86
  n209 -.-> n20
  n210 -.-> n104
  n211 -.-> n93
  n212 -.-> n135
  n213 -.-> n145
  n214 -.-> n5
  n214 -.-> n207
  n216 -.-> n115
  n220 -.-> n115
  n224 -.-> n140
  n227 -.-> n135
  n229 -.-> n115
```

## Time and finance

```mermaid
flowchart TD
  n221["calendar"]
  n222["calendar/plot"]
  n223["finance"]
  n1(["collections"])
  n3(["checksum"])
  n5(["io"])
  n12(["unicode"])
  n81(["digest"])
  n115(["plot"])
  n144(["rational"])
  n208(["tensor"])
  n224(["stats/core"])
  n222 --> n221
  n223 --> n221
  n221 -.-> n12
  n221 -.-> n144
  n221 -.-> n1
  n221 -.-> n5
  n222 -.-> n115
  n223 -.-> n81
  n223 -.-> n3
  n223 -.-> n224
  n223 -.-> n208
```

## Logic and solvers

```mermaid
flowchart TD
  n230["logic/rewrite"]
  n231["logic/sat"]
  n232["logic"]
  n233["bdd"]
  n234["fd"]
  n235["simplex"]
  n1(["collections"])
  n2(["binary"])
  n36(["dot"])
  n81(["digest"])
  n144(["rational"])
  n232 --> n233
  n232 --> n230
  n232 --> n231
  n230 -.-> n1
  n230 -.-> n81
  n231 -.-> n1
  n232 -.-> n2
  n232 -.-> n36
  n233 -.-> n1
  n234 -.-> n1
  n235 -.-> n1
  n235 -.-> n144
```

## Machine learning and NLP

```mermaid
flowchart TD
  n236["nn"]
  n237["nn/onnx"]
  n238["nn/llm"]
  n239["nn/whisper"]
  n240["ml"]
  n241["ml/io"]
  n242["ml/relation"]
  n243["ml/plot"]
  n279["nlp"]
  n280["nlp/tokenizers"]
  n281["nlp/morph"]
  n282["nlp/speech"]
  n283["nlp/draw"]
  n284["nlp/relation"]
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
  n209(["tensor/io"])
  n214(["sparse"])
  n217(["autograd"])
  n218(["fft"])
  n225(["stats/multivar"])
  n237 --> n236
  n238 --> n236
  n238 --> n280
  n239 --> n282
  n239 --> n238
  n241 --> n240
  n242 --> n240
  n243 --> n240
  n280 --> n279
  n281 --> n279
  n282 --> n279
  n283 --> n280
  n283 --> n282
  n284 --> n281
  n284 --> n282
  n236 -.-> n209
  n236 -.-> n217
  n237 -.-> n27
  n240 -.-> n214
  n240 -.-> n225
  n241 -.-> n43
  n241 -.-> n209
  n242 -.-> n135
  n243 -.-> n115
  n279 -.-> n6
  n279 -.-> n7
  n279 -.-> n41
  n279 -.-> n20
  n279 -.-> n16
  n280 -.-> n13
  n280 -.-> n27
  n281 -.-> n13
  n281 -.-> n84
  n282 -.-> n43
  n282 -.-> n93
  n282 -.-> n218
  n283 -.-> n114
  n284 -.-> n135
```

## Compiler and languages

```mermaid
flowchart TD
  n244["compiler"]
  n245["binfmt"]
  n246["binfmt/obj"]
  n247["x64"]
  n248["aarch64"]
  n249["native"]
  n250["link"]
  n251["language/c"]
  n252["language/cpp"]
  n253["language/haskell"]
  n254["language/prolog"]
  n255["language/scheme"]
  n256["language/lisp"]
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
  n233(["bdd"])
  n234(["fd"])
  n235(["simplex"])
  n246 --> n245
  n249 --> n247
  n249 --> n248
  n249 --> n245
  n250 --> n248
  n250 --> n245
  n252 --> n251
  n253 --> n252
  n244 -.-> n12
  n244 -.-> n1
  n245 -.-> n2
  n245 -.-> n12
  n245 -.-> n81
  n246 -.-> n84
  n246 -.-> n20
  n247 -.-> n2
  n248 -.-> n0
  n250 -.-> n1
  n251 -.-> n1
  n251 -.-> n5
  n251 -.-> n12
  n253 -.-> n4
  n253 -.-> n144
  n254 -.-> n2
  n254 -.-> n233
  n254 -.-> n235
  n254 -.-> n234
  n254 -.-> n4
  n255 -.-> n2
  n255 -.-> n140
  n255 -.-> n25
  n256 -.-> n140
  n256 -.-> n233
  n256 -.-> n5
  n256 -.-> n25
```

## Foreign interfaces

```mermaid
flowchart TD
  n257["ffi/model"]
  n258["ffi/marshal"]
  n259["ffi/runtime"]
  n260["ffi/win32/common"]
  n261["ffi/win32/model"]
  n262["ffi/win32/mock"]
  n263["sdl"]
  n264["ffi/win32/sdldriver"]
  n265["ffi/win32/native"]
  n0(["basis"])
  n2(["binary"])
  n12(["unicode"])
  n20(["json"])
  n251(["language/c"])
  n259 --> n258
  n261 --> n260
  n262 --> n261
  n263 --> n259
  n264 --> n260
  n264 --> n263
  n265 --> n259
  n265 --> n260
  n257 -.-> n20
  n257 -.-> n251
  n258 -.-> n12
  n258 -.-> n2
  n260 -.-> n0
  n261 -.-> n12
```

---

<sub>Generated by runedoc; do not edit.</sub>
