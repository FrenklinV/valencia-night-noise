# 01_valencia_data.R
# Builds valencia_data.rds from open data of the Ajuntament de Valencia:
#   - barrios (neighbourhood boundaries)
#   - night noise map (strategic noise map)
#   - green spaces (city gardens)
#   - population per barrio (Padron, 1 Jan 2024, read from the city's PDF)
#
# Run it once from the folder that contains this file.
# The first run takes a few minutes. Later runs use the cached downloads.
# If something looks wrong, delete valencia_raw.rds, noise_night.gpkg and
# padron2024.pdf and run it again.

# install.packages(c("sf", "dplyr", "stringr", "pdftools", "tidyr"))
library(sf); library(dplyr); library(stringr); library(pdftools); library(tidyr)
sf_use_s2(FALSE)

# ================= 1. DOWNLOAD (cached) =================
# REST service of the city geoportal. Returns plain polygons as GeoJSON.
q <- function(service, id) {
  read_sf(sprintf(
    "https://geoportal.valencia.es/server/rest/services/OPENDATA/%s/MapServer/%d/query?where=1%%3D1&outFields=*&f=geojson",
    service, id))
}

# The night noise layer is made of curved shapes, which the REST service can't
# return as GeoJSON. We read it from the WFS service and let GDAL straighten
# the curves while saving it to a local file.
url_health <- "WFS:https://geoportal.valencia.es/server/services/OPENDATA/Salud/MapServer/WFSServer?service=WFS&version=1.1.0"

if (!file.exists("noise_night.gpkg")) {
  gdal_utils("vectortranslate", source = url_health, destination = "noise_night.gpkg",
             options = c("-nlt", "PROMOTE_TO_MULTI", "-nlt", "CONVERT_TO_LINEAR",
                         "-nln", "noise_night", st_layers(url_health)$name[14]))
}

if (file.exists("valencia_raw.rds")) {
  raw <- readRDS("valencia_raw.rds")
} else {
  raw <- list(
    green   = q("MedioAmbiente", 8),                  # Espais Verds
    noise   = read_sf("noise_night.gpkg"),            # Mapa soroll nit
    barrios = q("UrbanismoEInfraestructuras", 224)    # Barris
  )
  saveRDS(raw, "valencia_raw.rds")
}

cat("green:", nrow(raw$green), "(expect 807) | noise:", nrow(raw$noise),
    "(expect 54) | barrios:", nrow(raw$barrios), "(expect 88)\n")

# ================= 2. CLEAN =================
lvl_col <- grep("^niv", names(raw$noise), ignore.case = TRUE, value = TRUE)[1]
cat("noise level column:", lvl_col, "\n")

prep <- function(x) st_make_valid(st_transform(x, 25830))   # ETRS89 / UTM 30N (metres)

green_sf <- prep(st_sf(id = seq_len(nrow(raw$green)), geometry = st_geometry(raw$green)))
noise_sf <- prep(st_sf(level = raw$noise[[lvl_col]], geometry = st_geometry(raw$noise)))

# barrio key = district number + "." + barrio number (e.g. "17.1"), same as the Padron table
barrios <- raw$barrios |>
  mutate(key = paste0(as.integer(substr(coddistbar, 1, 2)), ".",
                      as.integer(substr(coddistbar, 3, 3)))) |>
  prep()

# one barrio is drawn as two polygons: merge them
barrios_u <- barrios |>
  group_by(key) |>
  summarise(nombre = first(nombre), .groups = "drop")

# ================= 3. POPULATION (Padron, 1 January 2024) =================
pdf_file <- "padron2024.pdf"
if (!file.exists(pdf_file)) {
  download.file("https://www.valencia.es/estadistica/Padron/2024/Padron2024Cast.pdf",
                pdf_file, mode = "wb")
}
txt   <- paste(pdf_text(pdf_file), collapse = "\n")
start <- str_locate(txt, "1\\.3\\. Población en los barrios según sexo")[1, "start"]
end   <- str_locate(txt, "1\\.4\\. Población según sección censal")[1, "start"]
lines <- str_split(substr(txt, start, end), "\n")[[1]]
m <- str_match(lines,
  "(\\d{1,2}\\.\\d{1,2})\\.\\s+(.+?)\\s+(\\d{1,3}(?:\\.\\d{3})*)\\s+(\\d{1,3}(?:\\.\\d{3})*)\\s+(\\d{1,3}(?:\\.\\d{3})*)\\s*$")
m <- m[!is.na(m[, 1]), ]
pop <- data.frame(codbarrio = m[, 2], total = as.integer(gsub("\\.", "", m[, 4])))

barrios_pop <- barrios_u |> left_join(pop, by = c("key" = "codbarrio"))
barrios_pop$km2     <- as.numeric(st_area(barrios_pop)) / 1e6
barrios_pop$density <- round(barrios_pop$total / barrios_pop$km2)

cat("barrios:", nrow(barrios_pop), "(expect 87)\n")
cat("population:", sum(barrios_pop$total, na.rm = TRUE), "(expect 830606)\n")
cat("missing population:", sum(is.na(barrios_pop$total)), "(expect 0)\n")

# ================= 4. NOISE LEVELS PER BARRIO =================
# area (km2) of each noise level inside each barrio
noise_in <- st_intersection(barrios_pop["key"], noise_sf) |>
  st_collection_extract("POLYGON")
noise_in$km2 <- as.numeric(st_area(noise_in)) / 1e6

noise_wide <- noise_in |>
  st_drop_geometry() |>
  group_by(key, level) |>
  summarise(km2 = sum(km2), .groups = "drop") |>
  pivot_wider(names_from = level, values_from = km2,
              names_prefix = "lvl", values_fill = 0)

# ================= 5. GREEN SPACE PER BARRIO =================
green_in <- st_intersection(barrios_pop["key"], green_sf) |>
  st_collection_extract("POLYGON")
green_in$km2 <- as.numeric(st_area(green_in)) / 1e6

green_km2 <- green_in |>
  st_drop_geometry() |>
  group_by(key) |>
  summarise(green_km2 = sum(km2), .groups = "drop")

# ================= 6. PUT IT TOGETHER =================
res <- barrios_pop |>
  left_join(noise_wide, by = "key") |>
  left_join(green_km2, by = "key") |>
  mutate(across(starts_with("lvl"), ~ replace_na(.x, 0)),
         green_km2 = replace_na(green_km2, 0),
         green_m2_per_person = round(green_km2 * 1e6 / total, 1),
         green_share = round(100 * green_km2 / km2, 1))

d <- st_drop_geometry(res)

# share of the barrio's area with night noise at or above a level
# (level 3 = 55-60 dB(A), level 5 = 65-70 dB(A); see the report for how the levels were matched)
res$night55 <- pmin(100, round(100 * (d$lvl3 + d$lvl4 + d$lvl5 + d$lvl6) / res$km2, 1))
res$night65 <- pmin(100, round(100 * (d$lvl5 + d$lvl6) / res$km2, 1))

# ================= 7. SAVE =================
saveRDS(list(res = res, noise = noise_sf, green = green_sf), "valencia_data.rds")

cat("\nSaved valencia_data.rds\n")
print(summary(res$green_m2_per_person))
print(summary(res$night55))
