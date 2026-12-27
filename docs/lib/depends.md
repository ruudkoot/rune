# What depends on what

[Libraries](README.md)

In each area diagram, a square node is a library in that area (named as `rune --library NAME` takes it)
and a rounded node is a direct dependency in another area. A solid arrow points to a dependency
in the same area, and a dashed arrow points to a dependency in another area.

Every library other than `basis` implicitly depends on `basis`. An arrow that a path of other arrows already implies is left out, so that what
is left is the shape of the libraries rather than a wall of lines: the 1630 requirements between the 235 libraries become 552 arrows, leaving libraries with no other dependencies pointing directly to `basis`.

## The areas

How the areas rest on each other; each node shows an area and how many libraries it has, and
the number on an arrow is how many reduced cross-area dependencies lead from the one to the other.

```mermaid
flowchart LR
  a0["The Basis Library<br>(1)"]
  a1["Data structures, binary, and I/O<br>(6)"]
  a2["Mathematics<br>(20)"]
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
  a18["Logic and solvers<br>(4)"]
  a19["Machine learning and NLP<br>(14)"]
  a20["Compiler and languages<br>(13)"]
  a21["Foreign interfaces<br>(9)"]
  a11 -- 1 --> a9
  a11 -- 1 --> a5
  a11 -- 6 --> a1
  a11 -- 3 --> a2
  a11 -- 2 --> a4
  a11 -- 1 --> a6
  a20 -- 1 --> a10
  a20 -- 1 --> a9
  a20 -- 3 --> a5
  a20 -- 11 --> a1
  a20 -- 4 --> a18
  a20 -- 4 --> a2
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
  a18 -- 4 --> a1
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
  a2 -- 4 --> a1
  a2 -- 3 --> a12
  a2 -- 2 --> a18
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
  a16 -- 5 --> a2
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
  n149["math/nf"]
  n150["math/csa"]
  n151["math/curve"]
  n152["math/modform"]
  n153["math/lfun"]
  n154["compat/pari"]
  n155["compat/pari/plot"]
  n0(["basis"])
  n1(["collections"])
  n5(["io"])
  n16(["pretty/repl"])
  n84(["compress"])
  n101(["svg/draw"])
  n112(["pdf/draw"])
  n115(["plot"])
  n162(["sparse"])
  n179(["fd"])
  n180(["simplex"])
  n137 --> n144
  n138 --> n137
  n139 --> n7
  n139 --> n145
  n140 --> n137
  n141 --> n7
  n142 --> n141
  n143 --> n141
  n145 --> n137
  n146 --> n139
  n147 --> n146
  n148 --> n146
  n149 --> n148
  n150 --> n149
  n151 --> n147
  n151 --> n149
  n152 --> n151
  n153 --> n152
  n154 --> n138
  n154 --> n150
  n154 --> n153
  n155 --> n154
  n7 -.-> n0
  n138 -.-> n5
  n138 -.-> n84
  n140 -.-> n1
  n141 -.-> n1
  n142 -.-> n180
  n142 -.-> n179
  n143 -.-> n162
  n144 -.-> n0
  n145 -.-> n1
  n145 -.-> n16
  n155 -.-> n115
  n155 -.-> n101
  n155 -.-> n112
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
  n169(["calendar"])
  n172(["stats/core"])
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
  n22 -.-> n169
  n23 -.-> n169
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
  n28 -.-> n169
  n29 -.-> n43
  n31 -.-> n169
  n31 -.-> n172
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
  n169(["calendar"])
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
  n59 -.-> n169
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
  n169(["calendar"])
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
  n85 -.-> n169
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
  n7(["random"])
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
  n93 -.-> n7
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
  n162(["sparse"])
  n172(["stats/core"])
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
  n115 -.-> n172
  n116 -.-> n162
  n116 -.-> n141
  n117 -.-> n37
  n118 -.-> n38
  n120 -.-> n1
  n120 -.-> n7
  n121 -.-> n144
  n122 -.-> n162
  n122 -.-> n141
  n123 -.-> n86
  n123 -.-> n20
  n123 -.-> n43
```

## Science and engineering

```mermaid
flowchart TD
  n119["chem/draw"]
  n211["astro"]
  n212["astro/io"]
  n213["astro/ephem"]
  n214["astro/healpix"]
  n215["astro/plot"]
  n216["astro/relation"]
  n217["bio"]
  n218["bio/io"]
  n219["bio/plot"]
  n220["bio/graph"]
  n221["bio/relation"]
  n222["chem"]
  n223["chem/io"]
  n230["units"]
  n231["units/tensor"]
  n232["units/realinf"]
  n233["units/relation"]
  n234["units/plot"]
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
  n156(["tensor"])
  n165(["autograd"])
  n166(["fft"])
  n169(["calendar"])
  n172(["stats/core"])
  n119 --> n223
  n211 --> n230
  n212 --> n211
  n213 --> n211
  n214 --> n212
  n215 --> n213
  n215 --> n214
  n216 --> n212
  n218 --> n217
  n219 --> n218
  n220 --> n218
  n221 --> n218
  n222 --> n230
  n223 --> n222
  n231 --> n230
  n232 --> n230
  n233 --> n230
  n234 --> n230
  n119 -.-> n101
  n119 -.-> n114
  n211 -.-> n99
  n211 -.-> n172
  n211 -.-> n156
  n212 -.-> n84
  n212 -.-> n20
  n212 -.-> n43
  n214 -.-> n166
  n215 -.-> n115
  n216 -.-> n135
  n217 -.-> n172
  n217 -.-> n156
  n217 -.-> n6
  n218 -.-> n84
  n218 -.-> n20
  n218 -.-> n43
  n219 -.-> n115
  n220 -.-> n141
  n221 -.-> n135
  n222 -.-> n3
  n222 -.-> n148
  n222 -.-> n156
  n222 -.-> n141
  n222 -.-> n120
  n223 -.-> n84
  n223 -.-> n20
  n223 -.-> n43
  n230 -.-> n16
  n230 -.-> n4
  n230 -.-> n169
  n231 -.-> n165
  n232 -.-> n145
  n233 -.-> n135
  n234 -.-> n115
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
  n169(["calendar"])
  n134 --> n133
  n135 --> n133
  n136 --> n135
  n133 -.-> n13
  n133 -.-> n20
  n133 -.-> n169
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
  n156["tensor"]
  n157["tensor/io"]
  n158["tensor/image"]
  n159["tensor/audio"]
  n160["tensor/relation"]
  n161["tensor/realinf"]
  n162["sparse"]
  n163["sparse/io"]
  n164["sparse/plot"]
  n165["autograd"]
  n166["fft"]
  n167["fft/autograd"]
  n168["fft/plot"]
  n172["stats/core"]
  n173["stats"]
  n174["stats/relation"]
  n175["stats/io"]
  n176["stats/plot"]
  n2(["binary"])
  n5(["io"])
  n7(["random"])
  n16(["pretty/repl"])
  n20(["json"])
  n86(["zip"])
  n93(["audio"])
  n104(["image"])
  n115(["plot"])
  n135(["relation"])
  n140(["math/float"])
  n145(["math/realinf"])
  n157 --> n156
  n158 --> n156
  n159 --> n156
  n160 --> n156
  n161 --> n156
  n162 --> n156
  n163 --> n157
  n163 --> n162
  n164 --> n162
  n165 --> n156
  n166 --> n156
  n166 --> n172
  n167 --> n165
  n167 --> n166
  n168 --> n166
  n173 --> n162
  n173 --> n166
  n173 --> n165
  n174 --> n173
  n175 --> n157
  n175 --> n173
  n176 --> n173
  n156 -.-> n2
  n156 -.-> n7
  n156 -.-> n16
  n156 -.-> n140
  n157 -.-> n86
  n157 -.-> n20
  n158 -.-> n104
  n159 -.-> n93
  n160 -.-> n135
  n161 -.-> n145
  n162 -.-> n5
  n164 -.-> n115
  n168 -.-> n115
  n172 -.-> n7
  n172 -.-> n140
  n174 -.-> n135
  n176 -.-> n115
```

## Time and finance

```mermaid
flowchart TD
  n169["calendar"]
  n170["calendar/plot"]
  n171["finance"]
  n1(["collections"])
  n3(["checksum"])
  n5(["io"])
  n12(["unicode"])
  n81(["digest"])
  n115(["plot"])
  n144(["rational"])
  n156(["tensor"])
  n172(["stats/core"])
  n170 --> n169
  n171 --> n169
  n169 -.-> n12
  n169 -.-> n144
  n169 -.-> n1
  n169 -.-> n5
  n170 -.-> n115
  n171 -.-> n81
  n171 -.-> n3
  n171 -.-> n172
  n171 -.-> n156
```

## Logic and solvers

```mermaid
flowchart TD
  n177["logic"]
  n178["bdd"]
  n179["fd"]
  n180["simplex"]
  n1(["collections"])
  n2(["binary"])
  n36(["dot"])
  n81(["digest"])
  n144(["rational"])
  n177 --> n178
  n177 -.-> n2
  n177 -.-> n81
  n177 -.-> n36
  n178 -.-> n1
  n179 -.-> n1
  n180 -.-> n1
  n180 -.-> n144
```

## Machine learning and NLP

```mermaid
flowchart TD
  n181["nn"]
  n182["nn/onnx"]
  n183["nn/llm"]
  n184["nn/whisper"]
  n185["ml"]
  n186["ml/io"]
  n187["ml/relation"]
  n188["ml/plot"]
  n224["nlp"]
  n225["nlp/tokenizers"]
  n226["nlp/morph"]
  n227["nlp/speech"]
  n228["nlp/draw"]
  n229["nlp/relation"]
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
  n157(["tensor/io"])
  n162(["sparse"])
  n165(["autograd"])
  n166(["fft"])
  n172(["stats/core"])
  n182 --> n181
  n183 --> n181
  n183 --> n225
  n184 --> n227
  n184 --> n183
  n186 --> n185
  n187 --> n185
  n188 --> n185
  n225 --> n224
  n226 --> n224
  n227 --> n224
  n228 --> n225
  n228 --> n227
  n229 --> n226
  n229 --> n227
  n181 -.-> n157
  n181 -.-> n165
  n182 -.-> n27
  n185 -.-> n162
  n185 -.-> n172
  n186 -.-> n43
  n186 -.-> n157
  n187 -.-> n135
  n188 -.-> n115
  n224 -.-> n6
  n224 -.-> n7
  n224 -.-> n41
  n224 -.-> n20
  n224 -.-> n16
  n225 -.-> n13
  n225 -.-> n27
  n226 -.-> n13
  n226 -.-> n84
  n227 -.-> n43
  n227 -.-> n93
  n227 -.-> n166
  n228 -.-> n114
  n229 -.-> n135
```

## Compiler and languages

```mermaid
flowchart TD
  n189["compiler"]
  n190["binfmt"]
  n191["binfmt/obj"]
  n192["x64"]
  n193["aarch64"]
  n194["native"]
  n195["link"]
  n196["language/c"]
  n197["language/cpp"]
  n198["language/haskell"]
  n199["language/prolog"]
  n200["language/scheme"]
  n201["language/lisp"]
  n0(["basis"])
  n1(["collections"])
  n2(["binary"])
  n4(["source"])
  n5(["io"])
  n7(["random"])
  n12(["unicode"])
  n20(["json"])
  n25(["sexpr"])
  n81(["digest"])
  n84(["compress"])
  n140(["math/float"])
  n144(["rational"])
  n178(["bdd"])
  n179(["fd"])
  n180(["simplex"])
  n191 --> n190
  n194 --> n192
  n194 --> n193
  n194 --> n190
  n195 --> n193
  n195 --> n190
  n197 --> n196
  n198 --> n197
  n189 -.-> n12
  n189 -.-> n1
  n190 -.-> n2
  n190 -.-> n12
  n190 -.-> n81
  n191 -.-> n84
  n191 -.-> n20
  n192 -.-> n2
  n193 -.-> n0
  n195 -.-> n1
  n196 -.-> n1
  n196 -.-> n5
  n196 -.-> n12
  n198 -.-> n4
  n198 -.-> n144
  n199 -.-> n2
  n199 -.-> n178
  n199 -.-> n180
  n199 -.-> n179
  n199 -.-> n4
  n200 -.-> n2
  n200 -.-> n140
  n200 -.-> n25
  n201 -.-> n140
  n201 -.-> n178
  n201 -.-> n7
  n201 -.-> n5
  n201 -.-> n25
```

## Foreign interfaces

```mermaid
flowchart TD
  n202["ffi/model"]
  n203["ffi/marshal"]
  n204["ffi/runtime"]
  n205["ffi/win32/common"]
  n206["ffi/win32/model"]
  n207["ffi/win32/mock"]
  n208["sdl"]
  n209["ffi/win32/sdldriver"]
  n210["ffi/win32/native"]
  n0(["basis"])
  n2(["binary"])
  n12(["unicode"])
  n20(["json"])
  n196(["language/c"])
  n204 --> n203
  n206 --> n205
  n207 --> n206
  n208 --> n204
  n209 --> n205
  n209 --> n208
  n210 --> n204
  n210 --> n205
  n202 -.-> n20
  n202 -.-> n196
  n203 -.-> n12
  n203 -.-> n2
  n205 -.-> n0
  n206 -.-> n12
```

---

<sub>Generated by runedoc; do not edit.</sub>
