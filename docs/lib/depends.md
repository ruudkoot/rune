# What depends on what

[Libraries](README.md)

In each area diagram, a square node is a library in that area (named as `rune --library NAME` takes it)
and a rounded node is a direct dependency in another area. A solid arrow points to a dependency
in the same area, and a dashed arrow points to a dependency in another area.

Every library other than `basis` implicitly depends on `basis`. An arrow that a path of other arrows already implies is left out, so that what
is left is the shape of the libraries rather than a wall of lines: the 848 requirements between the 131 libraries become 314 arrows, leaving libraries with no other dependencies pointing directly to `basis`.

## The areas

How the areas rest on each other; each node shows an area and how many libraries it has, and
the number on an arrow is how many reduced cross-area dependencies lead from the one to the other.

```mermaid
flowchart LR
  a0["The Basis Library<br>(1)"]
  a1["Data structures, binary, and I/O<br>(5)"]
  a2["Testing<br>(5)"]
  a3["Text and terminals<br>(7)"]
  a4["Data formats<br>(15)"]
  a5["XML and Web<br>(22)"]
  a6["Networking and protocols<br>(12)"]
  a7["Cryptography and digests<br>(3)"]
  a8["Compression and archives<br>(7)"]
  a9["Audio and MIDI<br>(6)"]
  a10["Graphics<br>(18)"]
  a11["Databases<br>(4)"]
  a12["Mathematics, time, and finance<br>(5)"]
  a13["Logic and solvers<br>(4)"]
  a14["Compiler and languages<br>(8)"]
  a15["Foreign interfaces<br>(9)"]
  a9 -- 1 --> a7
  a9 -- 1 --> a4
  a9 -- 6 --> a1
  a9 -- 3 --> a12
  a9 -- 1 --> a2
  a9 -- 2 --> a3
  a9 -- 1 --> a5
  a14 -- 1 --> a8
  a14 -- 3 --> a4
  a14 -- 8 --> a1
  a14 -- 4 --> a13
  a14 -- 5 --> a12
  a14 -- 1 --> a2
  a14 -- 2 --> a3
  a8 -- 3 --> a7
  a8 -- 3 --> a1
  a8 -- 1 --> a12
  a8 -- 2 --> a2
  a8 -- 5 --> a3
  a7 -- 1 --> a4
  a7 -- 1 --> a1
  a7 -- 1 --> a0
  a7 -- 1 --> a5
  a4 -- 2 --> a8
  a4 -- 9 --> a1
  a4 -- 5 --> a10
  a4 -- 5 --> a12
  a4 -- 6 --> a3
  a4 -- 7 --> a5
  a1 -- 1 --> a3
  a1 -- 3 --> a0
  a11 -- 3 --> a4
  a11 -- 1 --> a1
  a11 -- 1 --> a12
  a11 -- 1 --> a2
  a11 -- 1 --> a3
  a11 -- 4 --> a5
  a15 -- 1 --> a14
  a15 -- 1 --> a4
  a15 -- 1 --> a1
  a15 -- 2 --> a3
  a15 -- 1 --> a0
  a10 -- 3 --> a8
  a10 -- 1 --> a7
  a10 -- 10 --> a1
  a10 -- 2 --> a12
  a10 -- 1 --> a2
  a10 -- 3 --> a3
  a10 -- 1 --> a0
  a10 -- 3 --> a5
  a13 -- 1 --> a7
  a13 -- 5 --> a1
  a13 -- 2 --> a12
  a13 -- 1 --> a3
  a12 -- 1 --> a7
  a12 -- 5 --> a1
  a12 -- 1 --> a2
  a12 -- 1 --> a3
  a12 -- 1 --> a0
  a6 -- 1 --> a9
  a6 -- 1 --> a8
  a6 -- 2 --> a7
  a6 -- 3 --> a4
  a6 -- 2 --> a1
  a6 -- 1 --> a2
  a6 -- 1 --> a0
  a6 -- 1 --> a5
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
  a5 -- 3 --> a12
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
  n1(["collections"])
  n4(["source"])
  n5(["io"])
  n12(["encoding"])
  n14(["pretty"])
  n35(["regex"])
  n37(["xml"])
  n49(["mathml"])
  n52(["xmldsig"])
  n53(["rdf"])
  n72(["zip"])
  n84(["geom2d"])
  n85(["geom3d"])
  n86(["svg"])
  n90(["image"])
  n105(["math"])
  n108(["calendar"])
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
  n18 -.-> n1
  n18 -.-> n14
  n18 -.-> n4
  n18 -.-> n5
  n19 -.-> n35
  n20 -.-> n12
  n20 -.-> n108
  n21 -.-> n108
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
  n25 -.-> n108
  n26 -.-> n37
  n28 -.-> n108
  n28 -.-> n105
  n29 -.-> n72
  n29 -.-> n52
  n30 -.-> n84
  n30 -.-> n90
  n30 -.-> n49
  n31 -.-> n72
  n31 -.-> n52
  n31 -.-> n53
  n32 -.-> n86
  n32 -.-> n85
  n32 -.-> n90
  n32 -.-> n49
```

## XML and Web

```mermaid
flowchart TD
  n33["idna"]
  n34["uri"]
  n35["regex"]
  n36["sgml"]
  n37["xml"]
  n38["xlink"]
  n39["xinclude"]
  n40["xdm"]
  n41["xpath"]
  n42["xsd"]
  n43["relaxng"]
  n44["xquery"]
  n45["xslt"]
  n46["xproc"]
  n47["css"]
  n48["html"]
  n49["mathml"]
  n50["mathml/draw"]
  n51["mathml/eval"]
  n52["xmldsig"]
  n53["rdf"]
  n54["rdf/http"]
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
  n55(["net/addr"])
  n60(["http"])
  n67(["digest"])
  n69(["pki"])
  n83(["color"])
  n87(["svg/draw"])
  n105(["math"])
  n107(["realinf"])
  n108(["calendar"])
  n34 --> n33
  n36 --> n37
  n37 --> n34
  n37 --> n47
  n38 --> n37
  n39 --> n37
  n40 --> n37
  n41 --> n35
  n41 --> n40
  n42 --> n41
  n43 --> n42
  n44 --> n42
  n45 --> n42
  n46 --> n39
  n46 --> n43
  n46 --> n44
  n46 --> n45
  n48 --> n37
  n49 --> n43
  n50 --> n49
  n51 --> n49
  n52 --> n37
  n53 --> n42
  n54 --> n53
  n33 -.-> n11
  n34 -.-> n55
  n35 -.-> n1
  n35 -.-> n11
  n37 -.-> n12
  n37 -.-> n13
  n41 -.-> n6
  n41 -.-> n18
  n46 -.-> n67
  n47 -.-> n14
  n47 -.-> n83
  n47 -.-> n4
  n47 -.-> n5
  n50 -.-> n87
  n51 -.-> n105
  n51 -.-> n107
  n52 -.-> n69
  n53 -.-> n67
  n53 -.-> n108
  n53 -.-> n24
  n54 -.-> n60
```

## Networking and protocols

```mermaid
flowchart TD
  n55["net/addr"]
  n56["net"]
  n57["net/sim"]
  n58["tls"]
  n59["quic"]
  n60["http"]
  n61["zmtp"]
  n62["jsonrpc"]
  n63["lsp"]
  n64["dap"]
  n65["jupyter"]
  n66["midi/net"]
  n0(["basis"])
  n1(["collections"])
  n2(["binary"])
  n6(["random"])
  n18(["json"])
  n34(["uri"])
  n68(["crypto"])
  n69(["pki"])
  n70(["compress"])
  n82(["midi"])
  n56 --> n55
  n57 --> n56
  n58 --> n56
  n59 --> n58
  n60 --> n59
  n61 --> n56
  n63 --> n62
  n64 --> n62
  n65 --> n61
  n66 --> n56
  n55 -.-> n0
  n56 -.-> n1
  n57 -.-> n6
  n58 -.-> n69
  n60 -.-> n18
  n60 -.-> n70
  n61 -.-> n2
  n62 -.-> n18
  n63 -.-> n34
  n65 -.-> n18
  n65 -.-> n68
  n66 -.-> n82
```

## Cryptography and digests

```mermaid
flowchart TD
  n67["digest"]
  n68["crypto"]
  n69["pki"]
  n0(["basis"])
  n2(["binary"])
  n25(["asn1"])
  n34(["uri"])
  n68 --> n67
  n69 --> n68
  n67 -.-> n0
  n68 -.-> n2
  n69 -.-> n34
  n69 -.-> n25
```

## Compression and archives

```mermaid
flowchart TD
  n70["compress"]
  n71["archive"]
  n72["zip"]
  n73["arj"]
  n74["lha"]
  n75["7z"]
  n76["tar"]
  n1(["collections"])
  n2(["binary"])
  n3(["checksum"])
  n6(["random"])
  n12(["encoding"])
  n14(["pretty"])
  n67(["digest"])
  n68(["crypto"])
  n108(["calendar"])
  n72 --> n70
  n72 --> n71
  n73 --> n70
  n73 --> n71
  n74 --> n70
  n74 --> n71
  n75 --> n70
  n75 --> n71
  n76 --> n70
  n76 --> n71
  n70 -.-> n2
  n70 -.-> n1
  n70 -.-> n67
  n70 -.-> n3
  n71 -.-> n108
  n71 -.-> n14
  n72 -.-> n12
  n72 -.-> n6
  n72 -.-> n68
  n73 -.-> n12
  n74 -.-> n12
  n75 -.-> n12
  n75 -.-> n6
  n75 -.-> n68
```

## Audio and MIDI

```mermaid
flowchart TD
  n77["riff"]
  n78["ogg"]
  n79["audio"]
  n80["wav"]
  n81["flac"]
  n82["midi"]
  n2(["binary"])
  n3(["checksum"])
  n5(["io"])
  n6(["random"])
  n11(["unicode"])
  n12(["encoding"])
  n18(["json"])
  n37(["xml"])
  n67(["digest"])
  n105(["math"])
  n106(["rational"])
  n80 --> n77
  n80 --> n79
  n81 --> n78
  n81 --> n79
  n82 --> n77
  n77 -.-> n2
  n77 -.-> n12
  n78 -.-> n2
  n78 -.-> n11
  n78 -.-> n3
  n79 -.-> n2
  n79 -.-> n6
  n79 -.-> n106
  n79 -.-> n105
  n80 -.-> n5
  n81 -.-> n5
  n81 -.-> n67
  n82 -.-> n18
  n82 -.-> n37
  n82 -.-> n106
```

## Graphics

```mermaid
flowchart TD
  n83["color"]
  n84["geom2d"]
  n85["geom3d"]
  n86["svg"]
  n87["svg/draw"]
  n88["icc"]
  n89["exif"]
  n90["image"]
  n91["png"]
  n92["jpeg"]
  n93["tiff"]
  n94["opentype"]
  n95["font"]
  n96["draw"]
  n97["pdf"]
  n98["pdf/draw"]
  n99["pdf/xmp"]
  n100["plot"]
  n0(["basis"])
  n1(["collections"])
  n2(["binary"])
  n3(["checksum"])
  n5(["io"])
  n6(["random"])
  n11(["unicode"])
  n12(["encoding"])
  n37(["xml"])
  n38(["xlink"])
  n53(["rdf"])
  n67(["digest"])
  n70(["compress"])
  n105(["math"])
  n108(["calendar"])
  n85 --> n84
  n86 --> n84
  n87 --> n91
  n87 --> n96
  n87 --> n86
  n88 --> n83
  n90 --> n88
  n91 --> n89
  n91 --> n90
  n92 --> n89
  n92 --> n90
  n93 --> n92
  n94 --> n84
  n95 --> n94
  n95 --> n90
  n96 --> n85
  n96 --> n95
  n97 --> n93
  n97 --> n94
  n98 --> n96
  n98 --> n97
  n99 --> n97
  n100 --> n96
  n83 -.-> n11
  n83 -.-> n1
  n84 -.-> n0
  n86 -.-> n70
  n86 -.-> n38
  n88 -.-> n2
  n88 -.-> n67
  n88 -.-> n12
  n89 -.-> n2
  n89 -.-> n1
  n91 -.-> n70
  n91 -.-> n5
  n92 -.-> n5
  n93 -.-> n70
  n94 -.-> n2
  n94 -.-> n1
  n94 -.-> n12
  n95 -.-> n3
  n95 -.-> n5
  n97 -.-> n37
  n99 -.-> n53
  n100 -.-> n6
  n100 -.-> n105
  n100 -.-> n108
```

## Databases

```mermaid
flowchart TD
  n101["sqlite"]
  n102["rdf/sqlite"]
  n103["relation"]
  n104["cube"]
  n3(["checksum"])
  n6(["random"])
  n12(["encoding"])
  n18(["json"])
  n24(["csv"])
  n28(["formula"])
  n34(["uri"])
  n35(["regex"])
  n37(["xml"])
  n53(["rdf"])
  n108(["calendar"])
  n102 --> n101
  n103 --> n101
  n104 --> n103
  n101 -.-> n12
  n101 -.-> n18
  n101 -.-> n108
  n101 -.-> n6
  n101 -.-> n35
  n101 -.-> n34
  n102 -.-> n53
  n103 -.-> n24
  n103 -.-> n3
  n104 -.-> n37
  n104 -.-> n28
```

## Mathematics, time, and finance

```mermaid
flowchart TD
  n105["math"]
  n106["rational"]
  n107["realinf"]
  n108["calendar"]
  n109["finance"]
  n0(["basis"])
  n1(["collections"])
  n3(["checksum"])
  n5(["io"])
  n6(["random"])
  n11(["unicode"])
  n67(["digest"])
  n107 --> n106
  n108 --> n106
  n109 --> n105
  n109 --> n108
  n105 -.-> n1
  n106 -.-> n0
  n107 -.-> n1
  n108 -.-> n11
  n108 -.-> n1
  n108 -.-> n5
  n109 -.-> n6
  n109 -.-> n67
  n109 -.-> n3
```

## Logic and solvers

```mermaid
flowchart TD
  n110["logic"]
  n111["bdd"]
  n112["fd"]
  n113["simplex"]
  n1(["collections"])
  n2(["binary"])
  n4(["source"])
  n14(["pretty"])
  n67(["digest"])
  n106(["rational"])
  n110 --> n111
  n110 -.-> n2
  n110 -.-> n14
  n110 -.-> n67
  n110 -.-> n106
  n110 -.-> n4
  n111 -.-> n1
  n112 -.-> n1
  n113 -.-> n1
  n113 -.-> n106
```

## Compiler and languages

```mermaid
flowchart TD
  n114["compiler"]
  n115["binfmt"]
  n116["language/c"]
  n117["language/cpp"]
  n118["language/haskell"]
  n119["language/prolog"]
  n120["language/scheme"]
  n121["language/lisp"]
  n1(["collections"])
  n2(["binary"])
  n4(["source"])
  n5(["io"])
  n6(["random"])
  n11(["unicode"])
  n18(["json"])
  n23(["sexpr"])
  n70(["compress"])
  n105(["math"])
  n106(["rational"])
  n111(["bdd"])
  n112(["fd"])
  n113(["simplex"])
  n117 --> n116
  n118 --> n117
  n114 -.-> n11
  n114 -.-> n1
  n115 -.-> n70
  n115 -.-> n18
  n116 -.-> n1
  n116 -.-> n5
  n116 -.-> n11
  n118 -.-> n4
  n118 -.-> n106
  n119 -.-> n2
  n119 -.-> n111
  n119 -.-> n113
  n119 -.-> n112
  n119 -.-> n4
  n120 -.-> n2
  n120 -.-> n106
  n120 -.-> n105
  n120 -.-> n23
  n121 -.-> n106
  n121 -.-> n105
  n121 -.-> n111
  n121 -.-> n6
  n121 -.-> n5
  n121 -.-> n23
```

## Foreign interfaces

```mermaid
flowchart TD
  n122["ffi/model"]
  n123["ffi/marshal"]
  n124["ffi/runtime"]
  n125["ffi/win32/common"]
  n126["ffi/win32/model"]
  n127["ffi/win32/mock"]
  n128["sdl"]
  n129["ffi/win32/sdldriver"]
  n130["ffi/win32/native"]
  n0(["basis"])
  n2(["binary"])
  n11(["unicode"])
  n18(["json"])
  n116(["language/c"])
  n124 --> n123
  n126 --> n125
  n127 --> n126
  n128 --> n124
  n129 --> n125
  n129 --> n128
  n130 --> n124
  n130 --> n125
  n122 -.-> n18
  n122 -.-> n116
  n123 -.-> n11
  n123 -.-> n2
  n125 -.-> n0
  n126 -.-> n11
```

---

<sub>Generated by runedoc; do not edit.</sub>
