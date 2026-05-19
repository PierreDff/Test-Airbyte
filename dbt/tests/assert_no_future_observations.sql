-- ============================================================
-- assert_no_future_observations
-- ============================================================
-- Règle de cohérence temporelle : aucune observation ne devrait avoir
-- un timestamp dans le futur. Si c'est le cas :
--   * l'horloge de la station est déréglée (timezone, NTP non sync)
--   * la conversion timezone Europe/Paris -> UTC s'est mal passée
--   * une erreur de saisie dans la source
--
-- On utilise une tolérance de 1 heure pour absorber les décalages
-- d'horloge "raisonnables" et éviter les faux positifs aux changements
-- d'heure (CEST/CET).
--
-- Si ce test échoue, il faut investiguer en priorité la conversion
-- timezone dans int_wu__* (champ observation_ts_local -> observation_ts_utc).

select
    station_sk,
    source_network,
    observation_ts_utc,
    current_timestamp                          as now_utc,
    (observation_ts_utc - current_timestamp)   as ecart
from {{ ref('fact_observation_meteo') }}
where observation_ts_utc > current_timestamp + interval '1 hour'
