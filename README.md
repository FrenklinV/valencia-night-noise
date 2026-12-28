# València: night noise and green space

Do the barrios (neighbourhoods) of València with more night noise have less green space per person? And which ones are bad on both?

**Read the report (maps, tables, code): https://frenklinv.github.io/valencia-night-noise/**

![Barrios that are noisy at night and short of green space](docs/figure5.png)

## What I found

- Barrios with more of their area in loud night noise do **not clearly** have less green space per person. The correlation is weak and not significant (Spearman rho 0.17 for night noise of 55 dB(A) or more, 0.01 for 65 dB(A) or more, among barrios with 3,000 people or more).
- A few barrios are in the noisiest quarter and the least green quarter at the same time. They are listed in the report (Table 3).
- As a check, my noise measure ranks the 19 districts in a similar way to the city's own 2017 noise report (Spearman rho 0.78).

It is a simple, descriptive look. See the limits below.

## Data

All from the Ajuntament de València:

| What | Source |
|---|---|
| Night noise map (Lnight) | Geoportal, health service (WFS) |
| City gardens (green spaces) | Geoportal, environment service |
| Barrio boundaries | Geoportal, urban planning service |
| Population per barrio (1 January 2024) | Padró municipal report (PDF), read with `pdftools` |

The 87 barrios add up to the city total in the report (830,606). The noise levels (1 to 6) come without dB ranges, so I matched them to the classes in the city's 2017 noise report by comparing areas.

## How to run it

You need R and these packages:

```r
install.packages(c("sf", "dplyr", "tidyr", "stringr", "pdftools",
                   "ggplot2", "ggspatial", "knitr", "rmarkdown"))
```

1. Build the data (needs internet, takes a few minutes the first time):
   ```r
   source("01_valencia_data.R")
   ```
   It downloads the layers and the PDF, and saves `valencia_data.rds`. Later runs use the files it already downloaded.
2. Render the report:
   ```r
   rmarkdown::render("valencia.Rmd")
   ```

The maps are drawn from the data only. They don't use a web basemap, so the report renders offline once `valencia_data.rds` exists.

If the city moves its layers, the download step may fail with a "cannot open" error. The service addresses are at the top of `01_valencia_data.R`.

## Files

| File | What it does |
|---|---|
| `01_valencia_data.R` | Downloads the data and builds `valencia_data.rds` |
| `valencia.Rmd` | The report |
| `docs/index.html` | The rendered report (GitHub Pages) |

## Limits

- **Noise levels are matched, not documented.** Levels 2 to 6 very likely mean 50-55, 55-60, 60-65, 65-70 and over 70 dB(A). Level 1 is probably 45-50. This is likely but not confirmed.
- **Area, not people.** The noise measure is the share of a barrio's area, not the number of residents exposed.
- **Years.** The population is from January 2024. I haven't confirmed the year of the noise map version in the geoportal.
- **Green space is partial.** Only gardens managed by the city are counted.
- **What the noise map covers.** Road traffic, rail and industry. It doesn't include nightlife noise.
- **Barrios are big and neighbours.** Averages hide differences inside a barrio, and the p-values are probably a bit optimistic. The census sections (about 590) would give more detail.

## Credits

Fuente de datos: Ajuntament de València - Dades Obertes (CC BY 4.0). The noise map, green spaces and barrio boundaries come from the geoportal, and the population from the Padró municipal report. Data obtained in December 2026. The values shown were processed and combined by me.

## Author

Frenklin Vata, MSc student in Geospatial Technologies
