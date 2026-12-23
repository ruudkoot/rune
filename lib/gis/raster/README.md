# Geospatial Raster

<!-- Area: Geospatial and GIS -->

Pure Standard ML '97 multi-band georeferenced rasters, OGC GeoTIFF 1.1 and
Cloud-Optimized GeoTIFF (COG) readers and writers, ESRI ASCII Grid, World
files, NASA SRTM `.hgt` elevation tiles, CRS warping, map algebra, and DEM
terrain and hydrological modeling.

## Modules

- `GeoRaster` -- multi-band `NoData`-aware georeferenced raster grid with affine geotransform, CRS metadata, overview pyramids, and lossless `Image.t` bridges.
- `GeoTiff` -- OGC GeoTIFF 1.1 (19-008r4) GeoKey and tag codec, COG validator and pyramid writer, O(1) spatial-bbox windowed tile reader, and PROJ shift-grid loader.
- `AsciiGrid` -- ESRI ASCII Grid (`.asc`), ESRI World file (`.tfw`/`.pgw`/`.jgw`/`.wld`), and NASA SRTM `.hgt` readers and writers.
- `RasterWarp` -- CRS reprojection, 8-kernel resampling (`Nearest`, `Bilinear`, `Bicubic`, `Lanczos3`, `Average`, `Mode`, `Min`, `Max`), cropping, mosaicking, and overview pyramids.
- `RasterOps` -- vector-to-raster `rasterize`, `polygonize`, zonal statistics, point/transect sampling, band math, focal filters, and NoData interpolation.
- `RasterDem` -- Horn/Zevenbergen-Thorne slope and aspect, standard/multi-directional hillshade, TRI/TPI/roughness, Marching Squares contours, viewshed, and D8 hydrology.
