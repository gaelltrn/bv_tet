# 12_climat_meteofrance.R -- Diagrammes climatiques à partir des données quotidiennes Météo-France
#
# Données (Météo-France, département 66, 1950-2024) :
# - RR     : précipitations en 24 h (de 06 h UTC le jour J à 06 h UTC le jour J+1),
#            affectées au jour J. Les cumuls mensuels sont donc décalés de 6 h.
# - TM     : moyenne quotidienne des températures horaires sous abri.
# - ETPMON : ETP quotidienne, formule de Penman-Monteith FAO-56
#            (fichier « autres paramètres » ; seules PERPIGNAN et TARGASONNE
#            en disposent sur 2015-2021).
#
# Stations retenues (aucune station du bassin n'a RR, TM et ETP complets) :
# - EUS (321 m), fond de vallée, avec l'ETP de PERPIGNAN ;
# - TARGASONNE (1 600 m), Cerdagne, altitude proche des replats de la haute Têt.

library(readr)
library(dplyr)
library(tidyr)
library(lubridate)
library(ggplot2)


# 0. Paramètres --------------------------------------------------------------

annees      <- 2015:2021
seuil_neige <- 1       # °C : précipitations comptées en neige si TM ≤ seuil
seuil_jours <- 25      # jours mesurés minimum pour retenir un mois
ratio_temp  <- 2       # mm par °C sur le graphique (2 = convention de Gaussen)
limites_y   <- NULL    # ex. c(-220, 110) pour comparer les stations à la même échelle

mois_fr <- c("J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D")


# 1. Lecture -----------------------------------------------------------------

meteo <- read_delim("data/raw/Q_66_previous-1950-2024_RR-T-Vent.csv",
                    delim = ";", trim_ws = TRUE, show_col_types = FALSE)
autres <- read_delim("data/raw/Q_66_previous-1950-2024_autres-parametres.csv",
                     delim = ";", trim_ws = TRUE, show_col_types = FALSE)


# 2. Inventaire des stations sur la période ------------------------------------

inv_meteo <- meteo %>%
  filter(as.numeric(AAAAMMJJ) %/% 10000 %in% annees) %>%
  group_by(NUM_POSTE, NOM_USUEL, ALTI) %>%
  summarise(n_RR = sum(!is.na(RR)), n_TM = sum(!is.na(TM)), .groups = "drop")

inventaire <- full_join(inv_meteo, inv_etp, by = c("NUM_POSTE", "NOM_USUEL")) %>%
  arrange(desc(ALTI))
print(inventaire, n = Inf)
write.csv(inventaire, "data/derived/inventaire_stations_66.csv", row.names = FALSE)

inv_etp <- autres %>%
  filter(as.numeric(AAAAMMJJ) %/% 10000 %in% annees) %>%
  group_by(NUM_POSTE, NOM_USUEL) %>%
  summarise(n_ETP       = sum(!is.na(ETPMON)),
            n_ETPGRILLE = sum(!is.na(ETPGRILLE)),
            n_NEIG      = sum(!is.na(NEIG)),
            .groups = "drop")


# 3. Fonction : du tableau journalier au diagramme climatique -------------------

diagramme_climatique <- function(station_rr_t, station_etp = station_rr_t) {
  
  # 3.1 Tableau journalier
  rr_t <- meteo %>%
    filter(NOM_USUEL == station_rr_t) %>%
    transmute(date = ymd(AAAAMMJJ), precip = RR, temp = TM)
  
  etp <- autres %>%
    filter(NOM_USUEL == station_etp) %>%
    transmute(date = ymd(AAAAMMJJ), etp = ETPMON)
  
  jour <- rr_t %>%
    left_join(etp, by = "date") %>%
    mutate(annee = year(date), mois = month(date)) %>%
    filter(annee %in% annees)
  
  stopifnot(nrow(jour) > 0, !any(duplicated(jour$date)))
  print(summary(jour[, c("precip", "temp", "etp")]))
  
  # Partition pluie / neige (un jour sans température est compté en pluie)
  jour <- jour %>%
    mutate(neige = if_else(!is.na(temp) & temp <= seuil_neige, precip, 0),
           pluie = precip - neige)
  
  # 3.2 Agrégation mensuelle : on compte les jours AVANT de résumer les valeurs
  mensuel <- jour %>%
    group_by(annee, mois) %>%
    summarise(n_precip = sum(!is.na(precip)),
              n_temp   = sum(!is.na(temp)),
              n_etp    = sum(!is.na(etp)),
              pluie    = sum(pluie, na.rm = TRUE),
              neige    = sum(neige, na.rm = TRUE),
              etp      = sum(etp,   na.rm = TRUE),
              temp     = mean(temp, na.rm = TRUE),
              .groups  = "drop") %>%
    mutate(pluie = if_else(n_precip >= seuil_jours & n_temp >= seuil_jours, pluie, NA_real_),
           neige = if_else(n_precip >= seuil_jours & n_temp >= seuil_jours, neige, NA_real_),
           etp   = if_else(n_etp  >= seuil_jours, etp,  NA_real_),
           temp  = if_else(n_temp >= seuil_jours, temp, NA_real_))
  
  # 3.3 Moyennes interannuelles : totaux pour les flux, moyenne pour la température
  climato <- mensuel %>%
    group_by(mois) %>%
    summarise(n_annees_precip = sum(!is.na(pluie)),
              n_annees_etp    = sum(!is.na(etp)),
              across(c(pluie, neige, etp, temp), ~ mean(.x, na.rm = TRUE)),
              .groups = "drop")
  
  # 3.4 Totaux annuels : seulement pour les années aux 12 mois complets
  annuel <- mensuel %>%
    group_by(annee) %>%
    summarise(n_mois_precip = sum(!is.na(pluie)),
              n_mois_etp    = sum(!is.na(etp)),
              n_mois_temp   = sum(!is.na(temp)),
              precip_mm     = sum(pluie + neige, na.rm = TRUE),
              etp_mm        = sum(etp,  na.rm = TRUE),
              temp_C        = mean(temp, na.rm = TRUE),
              .groups = "drop") %>%
    mutate(precip_mm = if_else(n_mois_precip == 12, precip_mm, NA_real_),
           etp_mm    = if_else(n_mois_etp    == 12, etp_mm,    NA_real_),
           temp_C    = if_else(n_mois_temp   == 12, temp_C,    NA_real_))
  
  # 3.5 Graphique
  # Apports au-dessus de zéro (pluie et neige côte à côte), ETP en dessous
  apports <- climato %>%
    pivot_longer(c(pluie, neige), names_to = "variable", values_to = "mm") %>%
    mutate(x = if_else(variable == "pluie", mois - 0.2, mois + 0.2),
           variable = factor(variable, levels = c("pluie", "neige"),
                             labels = c("Pluie", "Neige (équivalent en eau)")))
  
  pertes <- climato %>%
    transmute(x = mois, mm = -etp,
              variable = factor("Évapotranspiration potentielle"))
  
  alti <- inventaire$ALTI[inventaire$NOM_USUEL == station_rr_t][1]
  source_etp <- if (station_etp != station_rr_t) paste0("ETPMON de ", station_etp) else "ETPMON"
  echelle_txt <- if (ratio_temp == 2) "1 °C = 2 mm" else paste0("1 °C = ", ratio_temp, " mm")
  
  g <- ggplot() +
    geom_col(data = pertes,  aes(x = x, y = mm, fill = variable),
             width = 0.4, alpha = 0.6) +
    geom_col(data = apports, aes(x = x, y = mm, fill = variable), width = 0.38) +
    geom_hline(yintercept = 0, colour = "grey30", linewidth = 0.4) +
    geom_line(data = climato, aes(x = mois, y = ratio_temp * temp,
                                  colour = "Température moyenne"),
              linewidth = 0.9) +
    geom_point(data = climato, aes(x = mois, y = ratio_temp * temp,
                                   colour = "Température moyenne"),
               size = 1.8) +
    geom_label(data = climato,
               aes(x = mois, y = ratio_temp * temp,
                   label = format(round(temp, 1), decimal.mark = ",")),
               vjust = -0.6, size = 2.8, colour = "#d7191c",
               fill = "white", label.size = 0, alpha = 0.85) +
    annotate("text", x = -0.5, y = 8, label = "Apports", hjust = 0, vjust = 0,
             size = 3.2, colour = "grey30", fontface = "italic") +
    annotate("text", x = -0.5, y = -8, label = "Pertes\npotentielles", hjust = 0, vjust = 1,
             size = 3.2, colour = "grey30", fontface = "italic") +
    scale_fill_manual(values = c("Pluie"                          = "#2171b5",
                                 "Neige (équivalent en eau)"      = "#9ecae1",
                                 "Évapotranspiration potentielle" = "#fdae61"),
                      breaks = c("Pluie", "Neige (équivalent en eau)",
                                 "Évapotranspiration potentielle"),
                      name = NULL, drop = FALSE) +
    scale_colour_manual(values = c("Température moyenne" = "#d7191c"), name = NULL) +
    scale_x_continuous(breaks = 1:12, labels = mois_fr, limits = c(-0.6, 12.7)) +
    scale_y_continuous(name = "mm/mois",
                       limits = limites_y,
                       breaks = seq(-300, 300, by = 50),
                       labels = function(y) abs(y),
                       sec.axis = sec_axis(~ . / ratio_temp,
                                           name = "Température moyenne (°C)",
                                           breaks = seq(-10, 30, by = 10))) +
    labs(x = NULL,
         title = paste0("Diagramme climatique : ", station_rr_t, " (", alti, " m)"),
         subtitle = paste0("Moyennes ", min(mensuel$annee[!is.na(mensuel$pluie)]), "-",
                           max(mensuel$annee[!is.na(mensuel$pluie)]),
                           ". Échelle des températures : ", echelle_txt, "."),
         caption = paste0("Source : Météo-France (RR, TM, ", source_etp, ").\n",
                          "Neige : précipitations des jours où TM ≤ ", seuil_neige,
                          " °C (partition binaire).")) +
    theme_minimal(base_size = 11) +
    theme(plot.title = element_text(face = "bold"),
          plot.caption = element_text(colour = "grey40", hjust = 0),
          panel.grid.major.x = element_blank(),
          panel.grid.minor = element_blank(),
          legend.position = "bottom") +
    guides(fill = guide_legend(order = 1, nrow = 2), colour = guide_legend(order = 2))
  
  # 3.6 Export
  nom <- tolower(gsub("[^A-Za-z0-9]", "_", station_rr_t))
  write.csv(climato, paste0("data/derived/climat_mensuel_", nom, ".csv"), row.names = FALSE)
  write.csv(annuel,  paste0("data/derived/climat_annuel_",  nom, ".csv"), row.names = FALSE)
  ggsave(paste0("figures/diagramme_climatique_", nom, ".png"), g,
         width = 20, height = 14, units = "cm", dpi = 300)
  
  list(climato = climato, annuel = annuel, graphique = g)
}


# 4. Les deux stations ---------------------------------------------------------

eus        <- diagramme_climatique("EUS", station_etp = "PERPIGNAN")
targasonne <- diagramme_climatique("TARGASONNE")

eus$climato
eus$annuel
targasonne$climato
targasonne$annuel

# Précipitations annuelles moyennes
sum(eus$climato$pluie + eus$climato$neige)
sum(targasonne$climato$pluie + targasonne$climato$neige)

# Contrôle : les figures viennent-elles d'être enregistrées ?
file.info(c("figures/diagramme_climatique_eus.png",
            "figures/diagramme_climatique_targasonne.png"))[, "mtime", drop = FALSE]