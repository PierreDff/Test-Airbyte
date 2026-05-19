-- ============================================================
-- assert_dew_point_lte_temperature
-- ============================================================
-- Règle physique : le point de rosée (température à laquelle l'air
-- devient saturé en humidité) est par DÉFINITION inférieur ou égal
-- à la température ambiante.
--
-- Si dew_point_c > temperature_c, alors :
--   * soit le capteur est défectueux (drift de calibration)
--   * soit on a un bug de parsing / conversion d'unités
--   * soit on a inversé deux colonnes par erreur quelque part
--
-- Dans tous les cas, c'est une donnée à corriger ou exclure, pas une
-- mesure exploitable. D'où la sévérité 'error' (défaut).
--
-- Note : les NULL sont automatiquement exclus par la comparaison >.

select
    station_sk,
    observation_ts_utc,
    source_network,
    temperature_c,
    dew_point_c,
    (dew_point_c - temperature_c) as ecart_anormal_c
from {{ ref('fact_observation_meteo') }}
where dew_point_c > temperature_c
