# What depends on what

[Libraries](README.md)

In each area diagram, a square node is a library in that area (named as `rune --library NAME` takes it)
and a rounded node is a direct dependency in another area. A solid arrow points to a dependency
in the same area, and a dashed arrow points to a dependency in another area.

Every library other than `basis` implicitly depends on `basis`. An arrow that a path of other arrows already implies is left out, so that what
is left is the shape of the libraries rather than a wall of lines: the 1475 requirements between the 204 libraries become 475 arrows, leaving libraries with no other dependencies pointing directly to `basis`.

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
  a10["Graphics<br>(26)"]
  a11["Geospatial and GIS<br>(7)"]
  a12["Databases<br>(4)"]
  a13["Mathematics, time, and finance<br>(32)"]
  a14["Logic and solvers<br>(4)"]
  a15["Machine learning, NLP, and vision<br>(11)"]
  a16["Compiler and languages<br>(13)"]
  a17["Foreign interfaces<br>(9)"]
  a18["Science and engineering<br>(13)"]
  a9 -- 1 --> a7
  a9 -- 1 --> a4
  a9 -- 3 --> a1
  a9 -- 2 --> a13
  a9 -- 2 --> a3
  a9 -- 1 --> a5
  a16 -- 1 --> a8
  a16 -- 1 --> a7
  a16 -- 3 --> a4
  a16 -- 9 --> a1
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
  a4 -- 10 --> a1
  a4 -- 6 --> a10
  a4 -- 7 --> a13
  a4 -- 7 --> a3
  a4 -- 8 --> a5
  a1 -- 1 --> a3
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
  a15 -- 1 --> a8
  a15 -- 1 --> a4
  a15 -- 1 --> a12
  a15 -- 3 --> a10
  a15 -- 6 --> a13
  a15 -- 1 --> a2
  a15 -- 1 --> a3
  a15 -- 3 --> a5
  a13 -- 1 --> a9
  a13 -- 2 --> a8
  a13 -- 1 --> a7
  a13 -- 7 --> a1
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
  n125(["math/stats"])
  n126(["graph"])
  n148(["calendar"])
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
  n20 -.-> n148
  n21 -.-> n148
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
  n25 -.-> n148
  n26 -.-> n39
  n28 -.-> n148
  n28 -.-> n125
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
  n33 -.-> n126
  n34 -.-> n39
  n34 -.-> n126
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
  n124(["math/float"])
  n128(["math/realinf"])
  n148(["calendar"])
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
  n53 -.-> n124
  n53 -.-> n128
  n54 -.-> n71
  n55 -.-> n69
  n55 -.-> n148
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
  n148(["calendar"])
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
  n73 -.-> n148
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
  n124(["math/float"])
  n127(["rational"])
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
  n81 -.-> n124
  n83 -.-> n69
  n84 -.-> n18
  n84 -.-> n39
  n84 -.-> n127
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
  n108["mesh"]
  n109["mesh/io"]
  n110["mesh/draw"]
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
  n69(["digest"])
  n72(["compress"])
  n74(["zip"])
  n124(["math/float"])
  n125(["math/stats"])
  n126(["graph"])
  n148(["calendar"])
  n194(["chem"])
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
  n108 --> n87
  n109 --> n93
  n109 --> n94
  n109 --> n108
  n110 --> n102
  n110 --> n108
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
  n103 -.-> n125
  n103 -.-> n148
  n104 -.-> n124
  n104 -.-> n126
  n105 -.-> n33
  n106 -.-> n34
  n107 -.-> n194
  n108 -.-> n124
  n108 -.-> n126
  n108 -.-> n4
  n109 -.-> n74
  n109 -.-> n18
  n109 -.-> n39
```

## Geospatial and GIS

```mermaid
flowchart TD
  n111["gis"]
  n112["gis/io"]
  n113["gis/sqlite"]
  n114["gis/raster"]
  n115["gis/viz"]
  n116["gis/geoip"]
  n117["gis/network"]
  n18(["json"])
  n39(["xml"])
  n57(["net/addr"])
  n74(["zip"])
  n86(["geom2d"])
  n95(["tiff"])
  n102(["viz"])
  n118(["sqlite"])
  n124(["math/float"])
  n126(["graph"])
  n112 --> n111
  n113 --> n111
  n114 --> n111
  n115 --> n111
  n116 --> n111
  n117 --> n112
  n111 -.-> n86
  n111 -.-> n124
  n112 -.-> n18
  n112 -.-> n39
  n112 -.-> n74
  n113 -.-> n118
  n114 -.-> n95
  n115 -.-> n102
  n116 -.-> n57
  n117 -.-> n126
```

## Databases

```mermaid
flowchart TD
  n118["sqlite"]
  n119["rdf/sqlite"]
  n120["relation"]
  n121["cube"]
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
  n148(["calendar"])
  n119 --> n118
  n120 --> n118
  n121 --> n120
  n118 -.-> n12
  n118 -.-> n18
  n118 -.-> n148
  n118 -.-> n6
  n118 -.-> n37
  n118 -.-> n36
  n119 -.-> n55
  n120 -.-> n24
  n120 -.-> n3
  n121 -.-> n39
  n121 -.-> n28
```

## Mathematics, time, and finance

```mermaid
flowchart TD
  n122["math/algebra"]
  n123["math/nt"]
  n124["math/float"]
  n125["math/stats"]
  n126["graph"]
  n127["rational"]
  n128["math/realinf"]
  n129["math/poly"]
  n130["math/padic"]
  n131["math/linalg"]
  n132["math/nf"]
  n133["math/csa"]
  n134["math/curve"]
  n135["math/modform"]
  n136["math/lfun"]
  n137["compat/pari"]
  n138["compat/pari/plot"]
  n139["tensor"]
  n140["tensor/io"]
  n141["sparse"]
  n142["sparse/io"]
  n143["sparse/plot"]
  n144["autograd"]
  n145["fft"]
  n146["fft/autograd"]
  n147["fft/plot"]
  n148["calendar"]
  n149["finance"]
  n150["stats"]
  n151["stats/relation"]
  n152["stats/io"]
  n153["stats/plot"]
  n0(["basis"])
  n1(["collections"])
  n3(["checksum"])
  n5(["io"])
  n6(["random"])
  n11(["unicode"])
  n14(["pretty"])
  n69(["digest"])
  n72(["compress"])
  n74(["zip"])
  n81(["audio"])
  n89(["svg/draw"])
  n92(["image"])
  n100(["pdf/draw"])
  n103(["plot"])
  n120(["relation"])
  n156(["fd"])
  n157(["simplex"])
  n122 --> n127
  n123 --> n128
  n124 --> n139
  n125 --> n124
  n126 --> n141
  n128 --> n122
  n129 --> n123
  n130 --> n129
  n131 --> n129
  n132 --> n131
  n133 --> n132
  n134 --> n130
  n134 --> n132
  n135 --> n134
  n136 --> n135
  n137 --> n133
  n137 --> n136
  n138 --> n137
  n139 --> n127
  n140 --> n128
  n141 --> n139
  n142 --> n140
  n142 --> n141
  n143 --> n141
  n144 --> n124
  n145 --> n124
  n146 --> n144
  n146 --> n145
  n147 --> n145
  n148 --> n127
  n149 --> n125
  n149 --> n148
  n150 --> n141
  n150 --> n125
  n150 --> n144
  n151 --> n150
  n152 --> n140
  n152 --> n150
  n153 --> n150
  n122 -.-> n5
  n123 -.-> n6
  n126 -.-> n157
  n126 -.-> n156
  n127 -.-> n0
  n128 -.-> n1
  n134 -.-> n72
  n138 -.-> n103
  n138 -.-> n89
  n138 -.-> n100
  n139 -.-> n1
  n139 -.-> n6
  n139 -.-> n14
  n139 -.-> n5
  n140 -.-> n74
  n140 -.-> n92
  n140 -.-> n81
  n140 -.-> n120
  n143 -.-> n103
  n147 -.-> n103
  n148 -.-> n11
  n148 -.-> n1
  n148 -.-> n5
  n149 -.-> n69
  n149 -.-> n3
  n151 -.-> n120
  n153 -.-> n103
```

## Logic and solvers

```mermaid
flowchart TD
  n154["logic"]
  n155["bdd"]
  n156["fd"]
  n157["simplex"]
  n1(["collections"])
  n33(["dot"])
  n69(["digest"])
  n122(["math/algebra"])
  n127(["rational"])
  n154 --> n155
  n154 -.-> n69
  n154 -.-> n33
  n154 -.-> n122
  n155 -.-> n1
  n156 -.-> n1
  n157 -.-> n1
  n157 -.-> n127
```

## Machine learning, NLP, and vision

```mermaid
flowchart TD
  n158["nn"]
  n159["nn/onnx"]
  n160["nn/llm"]
  n161["ml"]
  n162["ml/io"]
  n163["ml/relation"]
  n164["ml/plot"]
  n195["nlp"]
  n196["nlp/speech"]
  n197["nlp/viz"]
  n198["nlp/rel"]
  n6(["random"])
  n12(["encoding"])
  n18(["json"])
  n37(["regex"])
  n39(["xml"])
  n72(["compress"])
  n88(["svg"])
  n102(["viz"])
  n103(["plot"])
  n120(["relation"])
  n125(["math/stats"])
  n140(["tensor/io"])
  n141(["sparse"])
  n144(["autograd"])
  n159 --> n158
  n160 --> n158
  n162 --> n161
  n163 --> n161
  n164 --> n161
  n196 --> n195
  n197 --> n196
  n198 --> n196
  n158 -.-> n144
  n160 -.-> n140
  n161 -.-> n141
  n161 -.-> n125
  n162 -.-> n39
  n162 -.-> n140
  n163 -.-> n120
  n164 -.-> n103
  n195 -.-> n12
  n195 -.-> n6
  n195 -.-> n37
  n195 -.-> n18
  n195 -.-> n72
  n196 -.-> n39
  n196 -.-> n140
  n197 -.-> n88
  n197 -.-> n102
```

## Compiler and languages

```mermaid
flowchart TD
  n165["compiler"]
  n166["binfmt"]
  n167["binfmt/obj"]
  n168["x64"]
  n169["aarch64"]
  n170["native"]
  n171["link"]
  n172["language/c"]
  n173["language/cpp"]
  n174["language/haskell"]
  n175["language/prolog"]
  n176["language/scheme"]
  n177["language/lisp"]
  n0(["basis"])
  n1(["collections"])
  n2(["binary"])
  n4(["source"])
  n5(["io"])
  n11(["unicode"])
  n18(["json"])
  n23(["sexpr"])
  n69(["digest"])
  n72(["compress"])
  n124(["math/float"])
  n127(["rational"])
  n155(["bdd"])
  n156(["fd"])
  n157(["simplex"])
  n167 --> n166
  n170 --> n168
  n170 --> n169
  n170 --> n166
  n171 --> n169
  n171 --> n166
  n173 --> n172
  n174 --> n173
  n165 -.-> n11
  n165 -.-> n1
  n166 -.-> n2
  n166 -.-> n11
  n166 -.-> n69
  n167 -.-> n72
  n167 -.-> n18
  n168 -.-> n2
  n169 -.-> n0
  n171 -.-> n1
  n172 -.-> n1
  n172 -.-> n5
  n172 -.-> n11
  n174 -.-> n4
  n174 -.-> n127
  n175 -.-> n2
  n175 -.-> n155
  n175 -.-> n157
  n175 -.-> n156
  n175 -.-> n4
  n176 -.-> n124
  n176 -.-> n23
  n177 -.-> n124
  n177 -.-> n155
  n177 -.-> n23
```

## Foreign interfaces

```mermaid
flowchart TD
  n178["ffi/model"]
  n179["ffi/marshal"]
  n180["ffi/runtime"]
  n181["ffi/win32/common"]
  n182["ffi/win32/model"]
  n183["ffi/win32/mock"]
  n184["sdl"]
  n185["ffi/win32/sdldriver"]
  n186["ffi/win32/native"]
  n0(["basis"])
  n2(["binary"])
  n11(["unicode"])
  n18(["json"])
  n172(["language/c"])
  n180 --> n179
  n182 --> n181
  n183 --> n182
  n184 --> n180
  n185 --> n181
  n185 --> n184
  n186 --> n180
  n186 --> n181
  n178 -.-> n18
  n178 -.-> n172
  n179 -.-> n11
  n179 -.-> n2
  n181 -.-> n0
  n182 -.-> n11
```

## Science and engineering

```mermaid
flowchart TD
  n187["astro"]
  n188["astro/plot"]
  n189["astro/relation"]
  n190["bio"]
  n191["bio/viz"]
  n192["bio/graph"]
  n193["bio/rel"]
  n194["chem"]
  n199["units"]
  n200["units/tensor"]
  n201["units/realinf"]
  n202["units/relation"]
  n203["units/plot"]
  n4(["source"])
  n14(["pretty"])
  n18(["json"])
  n39(["xml"])
  n72(["compress"])
  n87(["geom3d"])
  n88(["svg"])
  n103(["plot"])
  n120(["relation"])
  n124(["math/float"])
  n125(["math/stats"])
  n126(["graph"])
  n128(["math/realinf"])
  n144(["autograd"])
  n145(["fft"])
  n148(["calendar"])
  n188 --> n187
  n189 --> n187
  n191 --> n190
  n192 --> n190
  n193 --> n190
  n200 --> n199
  n201 --> n199
  n202 --> n199
  n203 --> n199
  n187 -.-> n72
  n187 -.-> n18
  n187 -.-> n39
  n187 -.-> n148
  n187 -.-> n145
  n188 -.-> n103
  n189 -.-> n120
  n190 -.-> n72
  n190 -.-> n125
  n190 -.-> n18
  n190 -.-> n39
  n191 -.-> n88
  n191 -.-> n103
  n192 -.-> n126
  n193 -.-> n120
  n194 -.-> n124
  n194 -.-> n126
  n194 -.-> n87
  n194 -.-> n72
  n194 -.-> n18
  n194 -.-> n39
  n199 -.-> n14
  n199 -.-> n4
  n199 -.-> n148
  n200 -.-> n144
  n201 -.-> n128
  n202 -.-> n120
  n203 -.-> n103
```

---

<sub>Generated by runedoc; do not edit.</sub>
