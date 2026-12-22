# Geospatial GeoIP and MaxMind DB

<!-- Area: Geospatial and GIS -->

Pure Standard ML '97 MaxMind DB (`.mmdb`) v2.0 binary search tree reader and
pointer-deduplicating writer over `lib/net/addr`, paired with typed GeoIP2
and GeoLite2 record decoders and encoders.

## Modules

- `Mmdb` -- MaxMind DB v2.0 reader, 24/28/32-bit IPv4/IPv6 binary search tree traversal (with IPv4-in-IPv6 `::/96` and `::ffff:0:0/96` semantics), all 15 MMDB data types, pointer-deduplicating builder, and `IpTrie` bridge.
- `GeoIp` -- typed GeoIP2/GeoLite2 City, Country, ASN, ISP, and Enterprise record codecs with localized name selection and WGS84 `GeoGeom.t` location coordinates.
