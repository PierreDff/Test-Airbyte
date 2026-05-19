-- ============================================================
-- assert_id_station_consistency
-- ============================================================
-- Audit du parsing JSONB InfoClimat.
--
-- Le JSON source structure les observations comme :
--   { "07015":      [{"id_station":"07015", ...}, ...],   <- clé externe = 07015
--     "00052":      [{"id_station":"00052", ...}, ...],   <- clé externe = 00052
--     ...
--   }
--
-- Donc à chaque observation, on a DEUX sources pour l'id de station :
--   1. La CLÉ externe du dict (extraite par jsonb_each)
--   2. Le champ 'id_station' DANS l'observation
--
-- Si ces deux valeurs divergent, c'est qu'on a un bug dans :
--   * le parsing JSONB de stg_infoclimat__observations
--   * ou (plus inquiétant) la source InfoClimat elle-même qui a corrompu
--     le mapping entre stations et leurs observations
--
-- Ce test est un GARDE-FOU contre une silencieuse confusion de stations
-- qui produirait des analyses erronées (ex: température de Lille
-- attribuée à Bergues).

select
    station_id          as id_externe_dict,
    id_station_in_obs   as id_interne_obs,
    observation_ts_utc,
    count(*)            as nb_observations
from {{ ref('stg_infoclimat__observations') }}
where station_id is not null
  and id_station_in_obs is not null
  and station_id <> id_station_in_obs
group by station_id, id_station_in_obs, observation_ts_utc
