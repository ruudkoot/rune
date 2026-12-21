# Geospatial SQLite Containers and PROJ Database

<!-- Area: Geospatial and GIS -->

Pure Standard ML '97 geospatial SQLite containers and authority catalog
readers built over `lib/gis` and `lib/sqlite` (`SqliteRtree`).

## Modules

- `GeoPackage` (`GEO_PACKAGE`) -- OGC GeoPackage 1.3/1.4 reader and writer supporting feature tables, `rtree_*` spatial indexes via registered `ST_MinX`/`ST_MaxX`/`ST_MinY`/`ST_MaxY`/`ST_IsEmpty` scalar functions, and tile pyramids.
- `MbTiles` (`MB_TILES`) -- MBTiles 1.3 reader and writer for vector (`pbf`) and raster (`png`/`jpg`/`webp`) tile pyramids with TMS row-flipping and TileJSON metadata.
- `SpatiaLite` (`SPATIA_LITE`) -- SpatiaLite binary geometry BLOB codec and `idx_*` `SqliteRtree` spatial query helpers.
- `ProjDb` (`PROJ_DB`) -- read-only query interface over standard PROJ `proj.db` SQLite catalogs loading EPSG/ESRI/IAU CRSs into `Crs.t` and `Crs.registry`.
