# Geospatial Visualization and Cartography

<!-- Area: Geospatial and GIS -->

Pure Standard ML '97 publication cartography, D3-geo adaptive spherical
resampling and clipping, map furniture, and collision-free geographic labeling
built over `lib/gis`, `lib/draw`, `lib/font`, and `lib/viz` with zero external
file-format dependencies.

Provides `GeoWorld` for compact embedded low-resolution world continent and
major-country outlines, cities, and synthetic elevation/choropleth fixtures; and
`GeoLabel` for `polylabel` polygon anchors, curved river/road/contour text via
`DrawTextPath`, and greedy/simulated-annealing collision-free label placement
with soft text halos.
