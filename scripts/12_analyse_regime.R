library(dplyr)
library(lubridate)
library(readr)
library(ggplot2)
library(tidyr)
Y0424010_QmnJ_n_1_non_glissant_ <- read_csv("data/raw/Y0424010_QmnJ(n=1_non-glissant).csv")
View(Y0424010_QmnJ_n_1_non_glissant_)

debit_moyen_journalier_tet <- Y0424010_QmnJ_n_1_non_glissant_ %>%
  select(`Date (TU)`, `Valeur (en m³/s)`)

debit_moyen_journalier_tet <- debit_moyen_journalier_tet %>%
  rename(date = `Date (TU)`, debit = `Valeur (en m³/s)`) %>%
  mutate(date  = ymd(date),
         annee = year(date),
         mois  = month(date))


#Débit moyen mensuel
debit_moyen_journalier_tet <- debit_moyen_journalier_tet %>%
  mutate(date  = as_date(ymd_hms(date, truncated = 3)),
         annee = year(date),
         mois  = month(date))

debit_moyen_mensuel_tet <- debit_moyen_journalier_tet %>%
  group_by(annee, mois) %>%
  summarise(debit_moyen = mean(debit, na.rm = TRUE),
            n_jours     = sum(!is.na(debit)),
            .groups = "drop") %>%
  filter(n_jours >= 25)

write.csv(debit_moyen_mensuel_tet, "data/derived/dmoymens.csv", row.names = FALSE)
#Module (Moyenne de tous les débits mensuels moyens)
module <- mean(debit_moyen_mensuel_tet$debit_moyen)
#Régime avec les moyennes interannuelles
regime <- debit_moyen_mensuel_tet %>%
  group_by(mois) %>%
  summarise(debit_moyen = mean(debit_moyen),
            n_annees    = n(),
            .groups = "drop") %>%
  mutate(cmd = debit_moyen / module)

regime

#Histogramme des débits moyens interannuels
library(ggplot2)

mois_fr <- c("Janv.", "Févr.", "Mars", "Avr.", "Mai", "Juin",
             "Juil.", "Août", "Sept.", "Oct.", "Nov.", "Déc.")

g_regime <- ggplot(regime, aes(x = factor(mois, levels = 1:12, labels = mois_fr),
                               y = debit_moyen)) +
  geom_col(fill = "#1f78b4") +
  geom_hline(yintercept = module, linetype = "dashed") +
  annotate("text", x = 12.4, y = module, label = "module",
           hjust = 1, vjust = -0.5, size = 3.5) +
  labs(x = NULL, y = "Débit moyen (m³/s)",
       title = "Débit moyen mensuel interannuel",
       subtitle = "Station hydrométrique de la Têt à Serdinya",
       caption = "Source : HydroPortail, station Y0424010.") +
  theme_minimal(base_size = 11) +
  theme(plot.title = element_text(face = "bold"),
        plot.caption = element_text(colour = "grey40", hjust = 0))

g_regime
ggsave("figures/debmoymens_tet_serdinya.png", g_regime,
       width = 16, height = 10, units = "cm", dpi = 300)


#Hydrogramme annuel
tet_2015 <- debit_moyen_mensuel_tet %>%
  filter(annee == 2015)
tet_2016 <- debit_moyen_mensuel_tet %>%
  filter(annee == 2016)
tet_2017 <- debit_moyen_mensuel_tet %>%
  filter(annee == 2017)
tet_2018 <- debit_moyen_mensuel_tet %>%
  filter(annee == 2018)
tet_2019 <- debit_moyen_mensuel_tet %>%
  filter(annee == 2019)
tet_2020 <- debit_moyen_mensuel_tet %>%
  filter(annee == 2020)
tet_2021 <- debit_moyen_mensuel_tet %>%
  filter(annee == 2021)

mois_fr <- c("J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D")

tet_mois <- debit_moyen_mensuel_tet %>%
  filter(annee %in% 2015:2021)
tet_mois_c <- tet_mois %>%
  complete(annee, mois = 1:12)

g_mois <- ggplot(tet_mois_c, aes(x = mois, y = debit_moyen)) +
  geom_hline(yintercept = module, linetype = "dashed", colour = "grey40") +
  geom_line(colour = "#1f78b4") +
  geom_point(colour = "#1f78b4", size = 1) +
  facet_wrap(~ annee, axes = "all_x") +
  scale_x_continuous(breaks = 1:12, labels = mois_fr, expand = c(0.02, 0.02)) +
  scale_y_continuous(breaks = seq(0, 20, by = 2.5),
                     labels = function(x) format(x, decimal.mark = ","),
                     limits = c(0, NA),
                     expand = expansion(mult = c(0, 0.05))) +
  labs(x = NULL, y = "Débit moyen mensuel (m³/s)",
       title = "Débits mensuels de la Têt à Serdinya",
       caption = paste0("Source : HydroPortail, station Y0424010. Tirets : module interannuel (",
                   format(round(module, 2), decimal.mark = ","), " m³/s).\n",
                   "Courbe interrompue : mois avec moins de 25 jours de mesure.")) +
  theme_minimal(base_size = 9) +
  theme(plot.title = element_text(face = "bold"),
        plot.caption = element_text(colour = "grey40", hjust = 0),
        panel.grid.minor = element_blank(),
        panel.spacing = unit(0.8, "lines"))
g_mois
ggsave("figures/debits_mensuels_annees.png", g_mois,
       width = 18, height = 16, units = "cm", dpi = 300)