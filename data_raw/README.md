# Data provenance

## Chicago burglary snapshot

`chicago_burglary_2020_2025_snapshot.csv` is a frozen extract from the City of
Chicago **Crimes - 2001 to Present** dataset, filtered to `BURGLARY` incidents
between 2020-01-01 and 2025-12-31.

- Source: https://data.cityofchicago.org/Public-Safety/Crimes-2001-to-Present/ijzp-q8t2
- Raw rows in the snapshot: 48,660
- Rows after date, coordinate, and duplicate checks: 48,351
- Snapshot coverage: 2020-01-01 to 2025-12-31

The source represents reported incidents rather than the true incidence of
burglary. Records can be revised, locations are privacy-protected, and reporting
rates can vary across places and time. Results should therefore not be interpreted
as individual-level risk or used as a stand-alone basis for enforcement decisions.

## Community-area boundaries

`chicago_community_areas.geojson` contains the 77 Chicago community-area
boundaries used for aggregation, adjacency construction, mapping, and area
normalisation.

- Source: https://data.cityofchicago.org/Facilities-Geographic-Boundaries/Boundaries-Community-Areas-current-/cauq-8yn6
- Analysis CRS for distance and density operations: EPSG:26916
