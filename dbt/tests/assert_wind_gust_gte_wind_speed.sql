-- ============================================================
-- assert_wind_gust_gte_wind_speed
-- ============================================================
-- Règle physique : la rafale (pointe instantanée) est par construction
-- supérieure ou égale à la vitesse moyenne du vent sur l'intervalle.
--
-- En pratique, cette règle peut être violée pour de petites valeurs
-- (capteurs amateurs WU avec décalages de calibration de 1-2 km/h,
-- arrondis numériques après conversion mph -> km/h). On accepte donc
-- une TOLÉRANCE de 1 km/h en faveur du capteur, et on signale en
-- 'warn' plutôt qu'en 'error' pour ne pas bloquer le pipeline sur
-- ces erreurs de mesure ponctuelles.
--
-- Si on observait un écart franc (rafale > 10 km/h en dessous du vent
-- moyen), ce serait suspect — à filtrer manuellement après identification.

{{ config(severity='warn') }}

select
    station_sk,
    observation_ts_utc,
    source_network,
    wind_speed_kmh,
    wind_gust_kmh,
    (wind_speed_kmh - wind_gust_kmh) as deficit_rafale_kmh
from {{ ref('fact_observation_meteo') }}
where wind_speed_kmh is not null
  and wind_gust_kmh is not null
  -- Tolérance de 1 km/h pour les arrondis et erreurs capteur
  and wind_gust_kmh < wind_speed_kmh - 1
