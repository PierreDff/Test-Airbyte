# GreenCoop Data Platform

Pipeline ELT pour le projet **Forecast 2.0** de GreenAndCoop — fournisseur coopératif
d'électricité d'origine renouvelable dans les Hauts-de-France.

Objectif : ingérer, transformer et fiabiliser des données météorologiques issues de
plusieurs réseaux hétérogènes (InfoClimat, Weather Underground) afin d'enrichir les
modèles de prévision de demande d'électricité de l'équipe Data Science.

## 🎯 État d'avancement

| Étape | Description | Statut |
|---|---|---|
| 0 — Environnement local | Postgres + Airbyte + DBT en local via Docker | ✅ |
| 1 — Ingestion Airbyte | 3 sources → 3 tables raw | ✅ |
| 2 — Transformations DBT | Star schema (staging → intermediate → marts) | ✅ |
| 3 — Optimisation index | 8 index sur la couche marts | ✅ |
| 4 — Tests qualité + doc | Tests DBT + lineage + doc auto-générée | ✅ |
| 5 — Déploiement AWS | RDS + ECS + CloudWatch | ✅ |

## 🏗️ Architecture locale

```
┌────────────────────────────────────────────────────────────────────┐
│                        Machine locale                              │
│                                                                    │
│  ┌────────────────┐   ┌──────────────────┐   ┌────────────────┐    │
│  │ Sources        │   │  Airbyte         │   │  PostgreSQL    │    │
│  │  • InfoClimat  ├──►│  (abctl / kind)  ├──►│  warehouse     │    │
│  │  • WU Excel    │   │  UI :8000        │   │  port 5432     │    │
│  └────────────────┘   └──────────────────┘   └────────┬───────┘    │
│                                                       │            │
│                              ┌────────────────────────┴───────┐    │
│                              │  Schémas du warehouse :        │    │
│                              │   raw → staging → intermediate │    │
│                              │     → marts (dim + fact)       │    │
│                              └────────────────▲───────────────┘    │
│                                               │                    │
│                              ┌────────────────┴────────────────┐   │
│                              │  DBT (venv Python local)        │   │
│                              │   Transformations + tests + doc │   │
│                              └─────────────────────────────────┘   │
└────────────────────────────────────────────────────────────────────┘
```

## ☁️ Architecture AWS (production)

```
┌─────────────────────────────────────────────────────────────────────────┐
│                              AWS Cloud                                  │
│                                                                         │
│  ┌────────────────┐   ┌──────────────────┐   ┌──────────────────────┐   │
│  │ Sources        │   │  Airbyte         │   │  Amazon RDS          │   │
│  │  • InfoClimat  ├──►│  (EC2/ECS)       ├──►│  PostgreSQL 16       │   │
│  │  • WU Excel    │   │                  │   │  greencoop_warehouse │   │
│  └────────────────┘   └──────────────────┘   └──────────┬───────────┘   │
│                                                         │               │
│                              ┌──────────────────────────┴───────────┐   │
│                              │  Schémas :                           │   │
│                              │   raw → staging → intermediate       │   │
│                              │     → marts (dim + fact)             │   │
│                              └──────────────────▲───────────────────┘   │
│                                                 │                       │
│  ┌──────────────────────────────────────────────┴───────────────────┐   │
│  │  Amazon ECS Fargate (scheduled task — toutes les heures)         │   │
│  │                                                                   │   │
│  │  ┌─────────────────────────────────────────────────────────────┐ │   │
│  │  │  Conteneur greencoop-dbt                                    │ │   │
│  │  │  Image : ECR → 329437500500.dkr.ecr.eu-west-3.amazonaws.com │ │   │
│  │  │  dbt build (run + test) → 133/133 PASS                      │ │   │
│  │  └─────────────────────────────────────────────────────────────┘ │   │
│  └───────────────────────────────────────────────────────────────────┘   │
│                                                                         │
│  ┌───────────────────────────────────┐                                  │
│  │  Amazon CloudWatch                │                                  │
│  │  Logs : /ecs/greencoop-dbt-task   │                                  │
│  └───────────────────────────────────┘                                  │
└─────────────────────────────────────────────────────────────────────────┘
```

Le modèle dimensionnel final dans `marts` :

```
            dim_weather_stations (6 stations)
                       ▲
                       │ station_sk (FK)
                       │
       ┌───────────────┴────────────────┐
       │ fact_observation_meteo (~4950) │
       └───────────────┬────────────────┘
                       │ date_sk (FK)
                       ▼
                  dim_date (731 jours)
```

## 📁 Arborescence

```
greencoop-data-platform/
├── docker-compose.yml          # PostgreSQL + pgAdmin
├── .env.example                # Variables d'env (template)
├── .gitignore
├── requirements.txt            # Dépendances Python (dbt + utils + openpyxl)
├── README.md
│
├── data/                       # Sources brutes versionnées
│   ├── station_infoclimat.json
│   ├── WeatherUndergroundIchtegemBE.xlsx       # Original WU (multi-onglets)
│   ├── WeatherUndergroundLaMadeleineFR.xlsx    # Original WU (multi-onglets)
│   ├── WU_Ichtegem_consolidated.xlsx           # Pré-traité pour Airbyte
│   └── WU_LaMadeleine_consolidated.xlsx        # Pré-traité pour Airbyte
│
├── scripts/
│   └── consolidate_wu.py       # Pré-traitement Excel multi-onglets → mono-onglet
│
├── postgres/
│   └── init/
│       └── 01_init_schemas.sql # Schémas raw/staging/intermediate/marts + rôles
│
└── dbt/
    ├── Dockerfile              # Image Docker DBT pour déploiement ECS
    ├── dbt_project.yml         # Config du projet DBT
    ├── profiles.yml            # Connexion DBT → warehouse (env vars)
    ├── packages.yml            # Dépendance dbt_utils
    ├── package-lock.yml
    ├── requirements.txt        # Dépendances DBT uniquement (pour Docker)
    │
    ├── models/
    │   ├── staging/            # 4 modèles : 1 source = 1 modèle, nettoyage minimal
    │   │   ├── _sources.yml
    │   │   ├── stg_infoclimat__observations.sql
    │   │   ├── stg_infoclimat__stations.sql
    │   │   ├── stg_wu__ichtegem.sql
    │   │   └── stg_wu__la_madeleine.sql
    │   │
    │   ├── intermediate/       # 5 modèles : conversions, UTC, UNION ALL
    │   │   ├── int_infoclimat__observations.sql
    │   │   ├── int_observations_unified.sql
    │   │   ├── int_stations_unified.sql
    │   │   ├── int_wu__ichtegem.sql
    │   │   └── int_wu__la_madeleine.sql
    │   │
    │   └── marts/              # 3 tables : star schema final
    │       ├── dim_date.sql
    │       ├── dim_weather_stations.sql
    │       └── fact_observation_meteo.sql
    │
    ├── seeds/
    │   ├── _seeds.yml
    │   └── wu_stations_metadata.csv     # Métadonnées des 2 stations WU
    │
    ├── tests/                  # Tests métier custom
    │   ├── assert_dew_point_lte_temperature.sql
    │   ├── assert_id_station_consistency.sql
    │   ├── assert_no_future_observations.sql
    │   └── assert_wind_gust_gte_wind_speed.sql
    │
    └── macros/
        ├── cardinal_to_degrees.sql      # Conversion 'NNW' → 337.5°
        └── generate_schema_name.sql     # Override DBT : noms de schémas propres
```

## 📦 Prérequis

- **Docker Desktop** (Windows/Mac) ou **Docker Engine** (Linux) — version récente
- **Python 3.10+** (pour DBT et le pré-traitement Excel)
- **8 Go de RAM disponibles** minimum (Airbyte est gourmand)
- **Git** (pour cloner le repo et pour Airbyte qui consomme nos sources via GitHub raw URLs)

---

# Étape 0 — Mise en place de l'environnement

## A) PostgreSQL warehouse — Docker Compose

### A.1 — Préparer les variables d'environnement

```bash
cd greencoop-data-platform
cp .env.example .env
# Optionnel : éditer .env pour changer les mots de passe
```

### A.2 — Démarrer le warehouse

```bash
docker compose up -d
```

### A.3 — Vérifier la santé du conteneur

```bash
docker compose ps
# postgres-warehouse doit être "Up (healthy)"

docker compose logs postgres-warehouse | tail -20
# Cherche "database system is ready to accept connections"
# et "Initialisation OK : schémas créés -> raw, staging, intermediate, marts"
```

### A.4 — Tester la connexion

```bash
docker compose exec postgres-warehouse \
  psql -U greencoop -d greencoop_warehouse -c "\dn"
```

Sortie attendue :

```
     Name      |  Owner
---------------+----------
 intermediate  | greencoop
 marts         | greencoop
 public        | greencoop
 raw           | greencoop
 staging       | greencoop
```

### A.5 — Interface graphique pgAdmin (optionnel)

- Aller sur <http://localhost:5050>
- Login : `admin@greencoop.local` / `admin` (cf. `.env`)
- Créer une connexion :
  - Host : `postgres-warehouse` (nom du service Docker)
  - Port : `5432`
  - User : `greencoop` (ou `dbt` pour ne voir que les schémas DBT)
  - Password : (cf. `.env`)

---

## B) Airbyte — via abctl

> ℹ️ **Pourquoi pas docker-compose ?** Airbyte a déprécié le déploiement docker-compose
> depuis la version 1.0 (mi-2024). L'outil officiel `abctl` orchestre Airbyte dans un
> cluster Kubernetes léger (kind) qui tourne lui-même dans Docker.

### B.1 — Installer abctl

```powershell
# Windows (PowerShell admin)
winget install Airbyte.abctl
```

### B.2 — Démarrer Airbyte

```powershell
abctl local install
```

### B.3 — Récupérer les credentials

```powershell
abctl local credentials
# → Email + mot de passe pour l'UI
```

### B.4 — Accéder à l'UI

Ouvrir <http://localhost:8000>

---

# Étape 1 — Ingestion Airbyte

## C) Pré-traitement des fichiers Excel WU

Les fichiers Weather Underground ont une date encodée en **nom d'onglet** (format `ddmmyy`)
plutôt qu'en colonne — Airbyte ne sait pas gérer plusieurs onglets. Un script de
consolidation extrait la date depuis le nom de l'onglet, l'ajoute comme colonne `Date`,
et produit un fichier mono-onglet.

```bash
python scripts/consolidate_wu.py
# Produit : data/WU_Ichtegem_consolidated.xlsx
#           data/WU_LaMadeleine_consolidated.xlsx
```

> ℹ️ **Justification ELT** : cette étape est une *adaptation de format* pour contourner
> une limitation du connecteur Airbyte (pas de support multi-onglets). Ce n'est pas une
> transformation métier — toute la logique business reste dans DBT.

## D) Configuration des sources Airbyte

3 sources configurées, toutes en mode **Full Refresh / Overwrite**, sync **horaire** :

| Source | Type | URL/Chemin |
|---|---|---|
| InfoClimat | File (JSON) | GitHub raw URL |
| WU La Madeleine | File (Excel) | GitHub raw URL |
| WU Ichtegem | File (Excel) | GitHub raw URL |

Destination : PostgreSQL `greencoop_warehouse`, schéma `raw`.

Tables créées :
- `raw.raw_infoclimat` — 1 ligne (JSONB, 4 stations)
- `raw.raw_madeleine` — ~1 908 lignes
- `raw.raw_ichtegem` — ~1 899 lignes

---

# Étape 2 — Transformations DBT

## E.1 — Couche staging (4 vues)

| Modèle | Rôle |
|---|---|
| `stg_infoclimat__stations` | Explose le JSONB `stations` → 4 lignes |
| `stg_infoclimat__observations` | Double explosion (`jsonb_each` + `jsonb_array_elements`) → ~1 143 lignes |
| `stg_wu__la_madeleine` | Parse les valeurs string avec unité (`"56.2 °F"` → `56.2`) via regex |
| `stg_wu__ichtegem` | Idem pour Ichtegem |

⚠️ **Aucune conversion d'unités à ce stade** — on parse et on cast seulement.

## E.2 — Couche intermediate (5 vues)

| Modèle | Rôle |
|---|---|
| `int_wu__la_madeleine` | °F → °C, mph → km/h, inHg → hPa, in → mm. Heure locale → UTC. Cardinal → degrés via macro |
| `int_wu__ichtegem` | Idem |
| `int_infoclimat__observations` | Pas de conversion (déjà en SI/UTC), juste alignement de schéma pour le UNION |
| `int_stations_unified` | UNION ALL des 6 stations + classification `professional` / `amateur` |
| `int_observations_unified` | UNION ALL → ~4 950 observations alignées |

## E.3 — Couche marts (3 tables)

| Modèle | Rôle | Volume |
|---|---|---|
| `dim_weather_stations` | Dim stations avec surrogate key `station_sk` (MD5 hash) | 6 lignes |
| `dim_date` | Dim calendrier avec `is_weekend`, `season`, `is_holiday_fr` | 731 lignes |
| `fact_observation_meteo` | Table de faits avec FK `station_sk` + `date_sk` | ~4 950 lignes |

## E.4 — Seeds et macros

- **Seed `wu_stations_metadata.csv`** : métadonnées des 2 stations WU (latitude,
  longitude, hardware, software, etc.) extraites du brief de mission Ouly. Versionné
  avec le code.
- **Macro `cardinal_to_degrees`** : conversion des directions de vent cardinales
  (`'NNW'` → `337.5°`) — réutilisable sur les 2 stations WU.
- **Macro `generate_schema_name`** (override DBT) : force les noms de schémas à
  `staging`, `intermediate`, `marts` (sans préfixage du profil).

## E.5 — Exécution complète

```bash
cd dbt
dbt deps                # Installe dbt_utils
dbt seed                # Charge wu_stations_metadata
dbt run                 # Exécute les 12 modèles dans le bon ordre

# Vérification : compter les lignes dans la fact
psql -U dbt -d greencoop_warehouse -c \
  "SELECT count(*) FROM marts.fact_observation_meteo;"
# → 4950
```

---

# Étape 3 — Optimisation des index

Les 3 tables marts sont indexées via un `post_hook` DBT qui exécute des `CREATE INDEX`
après le `CREATE TABLE AS`. On utilise `post_hook` plutôt que la syntaxe `indexes` de
`dbt-postgres` pour pouvoir nommer explicitement les index (la syntaxe `indexes` génère
des hashs MD5 illisibles).

## F.1 — Liste des 8 index

| Table | Colonnes | Type | Rôle |
|---|---|---|---|
| `dim_weather_stations` | `station_sk` | UNIQUE | PK technique |
| `dim_weather_stations` | `(station_id, source_network)` | INDEX | Lookup par clé naturelle |
| `dim_date` | `date_sk` | UNIQUE | PK technique |
| `dim_date` | `date` | INDEX | Filtre temporel côté dim |
| `fact_observation_meteo` | `(station_sk, observation_ts_utc)` | UNIQUE | Garde-fou anti-doublons + filtre station+période |
| `fact_observation_meteo` | `station_sk` | INDEX | FK vers dim_weather_stations |
| `fact_observation_meteo` | `date_sk` | INDEX | FK vers dim_date |
| `fact_observation_meteo` | `observation_ts_utc` | INDEX | Filtre temporel cross-station |

Convention de nommage : `<table>_<colonnes>_uk` pour UNIQUE, `<table>_<colonnes>_idx`
pour les autres.

## F.2 — Application

```bash
cd dbt
dbt run --select marts --full-refresh
# Le full-refresh est nécessaire : DBT doit recréer les tables pour appliquer
# le nouveau post_hook.

# Vérification : 8 index créés
psql -U dbt -d greencoop_warehouse -c \
  "SELECT tablename, indexname FROM pg_indexes
   WHERE schemaname = 'marts' ORDER BY tablename, indexname;"
```

## F.3 — Benchmark avant / après

Mesures réelles avec `EXPLAIN (ANALYZE, BUFFERS)` sur 3 exécutions, meilleur temps gardé :

| Pattern de requête | Sans index | Avec index | Gain |
|---|---|---|---|
| Historique d'une station sur 3 jours | 1.17 ms | 0.38 ms | **× 3** |
| Fenêtre temporelle 2h, toutes stations | 0.72 ms | 0.13 ms | **× 5** |
| Agrégation globale par station (Hash Join préservé) | 4.80 ms | 3.57 ms | × 1.4 |

---

# Étape 4 — Tests qualité et documentation

## G.1 — Tests génériques DBT (120 tests)

Déclarés en YAML sur chaque couche (`_staging.yml`, `_intermediate.yml`, `_marts.yml`) :
`unique`, `not_null`, `relationships`, `accepted_values`, `dbt_utils.unique_combination_of_columns`,
`dbt_utils.expression_is_true`.

## G.2 — Tests métier custom (4 tests)

| Test | Règle |
|---|---|
| `assert_no_future_observations` | Aucune observation postérieure à NOW() |
| `assert_wind_gust_gte_wind_speed` | Rafale ≥ vitesse vent |
| `assert_dew_point_lte_temperature` | Point de rosée ≤ température |
| `assert_id_station_consistency` | IDs stations cohérents entre raw et marts |

## G.3 — Résultats

```
PASS=133  WARN=0  ERROR=0  SKIP=0  TOTAL=133
```

## G.4 — Documentation DBT

```bash
cd dbt
dbt docs generate    # Génère target/catalog.json + manifest.json
dbt docs serve       # UI interactive sur http://localhost:8080
# → lineage graph interactif, descriptions des modèles et colonnes
```

---

# Étape 5 — Déploiement AWS

## H.1 — Amazon RDS (PostgreSQL)

- Instance : `db.t3.micro` — région `eu-west-3` (Paris)
- Base : `greencoop_warehouse`
- Endpoint : `greencoop-db.cpqs0ai6cdtm.eu-west-3.rds.amazonaws.com`
- Sauvegardes automatiques : **activées, rétention 7 jours**
- Credentials : gérés via AWS Secrets Manager

## H.2 — Amazon ECR

Repo privé `greencoop-dbt` pour stocker l'image Docker DBT.

```powershell
# Authentification Docker → ECR
aws ecr get-login-password --region eu-west-3 | docker login --username AWS --password-stdin 329437500500.dkr.ecr.eu-west-3.amazonaws.com

# Build de l'image (depuis dbt/)
docker build -t greencoop-dbt .

# Tag + push
docker tag greencoop-dbt:latest 329437500500.dkr.ecr.eu-west-3.amazonaws.com/greencoop-dbt:latest
docker push 329437500500.dkr.ecr.eu-west-3.amazonaws.com/greencoop-dbt:latest
```

## H.3 — Amazon ECS Fargate

- Cluster : `greencoop-cluster`
- Task Definition : `greencoop-dbt-task` (0.5 vCPU, 1 GB RAM)
- Variables d'environnement injectées : `DBT_HOST`, `DBT_USER`, `DBT_PASSWORD`
- Tâche planifiée : `greencoop-dbt-daily` — **toutes les heures** (`rate(1 hour)`)

Délai de mise à disposition des données : **≤ 1 heure** après chaque sync Airbyte.

## H.4 — Amazon CloudWatch

Logs centralisés dans le groupe `/ecs/greencoop-dbt-task`.
Accessible via AWS Console → CloudWatch → Log groups.

## H.5 — Permissions RDS requises pour le rôle `dbt`

```sql
GRANT USAGE ON SCHEMA raw TO dbt;
GRANT SELECT ON ALL TABLES IN SCHEMA raw TO dbt;
ALTER DEFAULT PRIVILEGES IN SCHEMA raw GRANT SELECT ON TABLES TO dbt;
```

## H.6 — Se connecter à la plateforme AWS (procédure complète)

> ⚠️ RDS et EC2 doivent être démarrés **avant** d'ouvrir les tunnels SSH.

### 1. Console AWS — démarrer les services

1. **RDS** → Databases → `greencoop-db` → **Start** → attendre statut **Available**
2. **EC2** → Instances → `greencoop-airbyte` → **Start** → attendre statut **Running** → récupérer ip pour connexion ssh
3. **ECS** → Clusters → `greencoop-cluster` → Scheduled tasks → `greencoop-dbt-daily` → activer la règle EventBridge

### 2. Terminal 1 — Tunnel Airbyte UI (port 8000)

```powershell
ssh -i "C:\Users\redho\Documents\projetcode\dataengineer\Projet8\greencoop-key.pem" -L 8000:localhost:8000 ubuntu@ip.EC2.mettre.ici -N
```

→ Laisser ouvert. Airbyte accessible sur <http://localhost:8000>

### 3. Terminal 2 — Tunnel RDS / pgAdmin (port 5433)

```powershell
ssh -i "C:\Users\redho\Documents\projetcode\dataengineer\Projet8\greencoop-key.pem" -L 5433:greencoop-db.cpqs0ai6cdtm.eu-west-3.rds.amazonaws.com:5432 ubuntu@ip.EC2.mettre.ici -N
```

→ Laisser ouvert. Dans pgAdmin : host `localhost`, port `5433`, database `greencoop_warehouse`, user `greencoop`.

> Le port **5433** (et non 5432) évite le conflit avec le PostgreSQL Docker local.

### 4. Terminal 3 — Shell SSH EC2 (commandes kubectl, logs…)

```powershell
ssh -i "C:\Users\redho\Documents\projetcode\dataengineer\Projet8\greencoop-key.pem" ubuntu@ip.EC2.mettre.ici
```

### 5. Terminal 4 — DBT docs et lineage (local, indépendant d'AWS)

```powershell
cd dbt
.venv\Scripts\activate
dbt docs generate
dbt docs serve
```

→ Lineage interactif sur <http://localhost:8080>

---

## ✅ Checklist de validation globale

**Étape 0**
- [ ] `docker compose ps` → `postgres-warehouse` en `healthy`
- [ ] `\dn` dans psql affiche `raw`, `staging`, `intermediate`, `marts`
- [ ] pgAdmin accessible sur <http://localhost:5050> *(optionnel)*
- [ ] `abctl local status` → chart `airbyte-abctl` en `deployed`
- [ ] UI Airbyte accessible sur <http://localhost:8000>
- [ ] Test de connexion Airbyte → `host.docker.internal:5432` ✅
- [ ] `dbt debug` → `All checks passed!`

**Étape 1**
- [ ] `python scripts/consolidate_wu.py` exécuté sans erreur
- [ ] 3 sources Airbyte configurées, test de connexion ✅ sur chacune
- [ ] 3 syncs lancées avec succès
- [ ] `raw.raw_infoclimat`, `raw.raw_madeleine`, `raw.raw_ichtegem` peuplées

**Étape 2**
- [ ] `dbt deps` + `dbt seed` + `dbt run` passent sans erreur
- [ ] 4 vues dans `staging`, 5 dans `intermediate`, 3 tables dans `marts`
- [ ] `SELECT count(*) FROM marts.fact_observation_meteo` → 4950
- [ ] `SELECT count(*) FROM marts.dim_weather_stations` → 6

**Étape 3**
- [ ] `dbt run --select marts --full-refresh` recrée les tables avec leurs index
- [ ] `SELECT count(*) FROM pg_indexes WHERE schemaname = 'marts'` → 8

**Étape 4**
- [ ] `dbt build` → `PASS=133 WARN=0 ERROR=0`
- [ ] `dbt docs generate && dbt docs serve` → lineage visible sur localhost:8080

**Étape 5**
- [ ] RDS accessible depuis pgAdmin
- [ ] 3 tables RAW peuplées sur RDS (1 / 1908 / 1899 lignes)
- [ ] Image Docker pushée sur ECR
- [ ] Tâche ECS planifiée active (`rate(1 hour)`)
- [ ] `dbt build` ECS → `PASS=133` dans CloudWatch
- [ ] Sauvegardes RDS activées (7 jours)

---

## 🛠 Pièges fréquents rencontrés

| Symptôme | Cause | Correction |
|---|---|---|
| `port 5432 already in use` au `docker compose up` | Un service `postgresql-x64-XX` Windows tourne et occupe le port | `services.msc` → arrêter le service, le passer en démarrage manuel |
| `abctl local install --volume <path>` échoue sur Windows | Le flag `--volume` n'accepte pas les chemins avec lettre de lecteur | Ne pas utiliser `--volume`. Passer par GitHub raw URLs pour les fichiers |
| Airbyte ne se connecte pas à `localhost:5432` | `localhost` côté Airbyte = le pod kind, pas l'hôte | Utiliser `host.docker.internal` (Win/Mac) ou IP du host (Linux) |
| Airbyte écrit mais DBT ne voit aucune table dans `raw` | Le rôle `airbyte` n'a pas `CREATE`/`TEMPORARY` sur la database | `GRANT CREATE, TEMPORARY ON DATABASE greencoop_warehouse TO airbyte;` |
| `dbt run` → `permission denied for schema staging` | Le rôle `dbt` n'a pas `USAGE, CREATE` sur le schéma | Voir `01_init_schemas.sql` — relancer le `down -v && up -d` si volume préexistant |
| `dbt debug` → `Could not find profile` | Lancé depuis le mauvais dossier OU `DBT_PROFILES_DIR` non défini | Se placer dans `dbt/` et utiliser `--profiles-dir .` ou exporter `DBT_PROFILES_DIR=./dbt` |
| Erreurs SQL avec `column "Date" does not exist` | Airbyte préserve la casse mixte des colonnes Excel | Citer les colonnes avec `"..."` dans le SQL staging |
| Excel WU pré-traité a 1 onglet mais 0 ligne | Le script lit le premier onglet uniquement et écrase | Vérifier que `wb_dst.active` est bien renommé/vide avant d'écrire |
| ECS `permission denied for table raw_*` | Le rôle `dbt` n'a pas SELECT sur le schéma `raw` dans RDS | `GRANT USAGE ON SCHEMA raw TO dbt; GRANT SELECT ON ALL TABLES IN SCHEMA raw TO dbt;` |
| `Dockerfile` ignoré par Docker build sur Windows | Windows crée `Dockerfile.txt` par défaut | `Rename-Item Dockerfile.txt Dockerfile` dans PowerShell |
| Cluster ECS : erreur `Unable to assume the service linked role` | Premier usage d'ECS sur le compte, rôle IAM absent | `aws iam create-service-linked-role --aws-service-name ecs.amazonaws.com` |

---

## 🧹 Commandes utiles

```bash
# --- Docker / Postgres (local)
docker compose stop                    # garde les données
docker compose down                    # supprime les conteneurs (garde le volume)
docker compose down -v                 # ⚠️ supprime aussi les données
docker compose logs -f postgres-warehouse

# --- Airbyte
abctl local status
abctl local credentials
abctl local uninstall                  # désinstalle (garde les données)

# --- DBT (depuis le dossier dbt/, profiles-dir exporté)
dbt deps                               # installe les packages
dbt seed                               # charge les CSV des seeds
dbt run                                # exécute tous les modèles
dbt run --select stg_wu__la_madeleine  # un seul modèle
dbt run --select staging               # toute une couche (staging/intermediate/marts)
dbt run --select +marts                # marts ET tout ce dont elle dépend
dbt run --full-refresh                 # force le DROP + CREATE des tables
dbt build                              # run + test en une commande
dbt docs generate && dbt docs serve    # doc + lineage interactif (port 8080)
dbt clean                              # supprime target/ et dbt_packages/

# --- Docker / ECR (AWS)
aws ecr get-login-password --region eu-west-3 | docker login --username AWS --password-stdin 329437500500.dkr.ecr.eu-west-3.amazonaws.com
docker build -t greencoop-dbt .
docker tag greencoop-dbt:latest 329437500500.dkr.ecr.eu-west-3.amazonaws.com/greencoop-dbt:latest
docker push 329437500500.dkr.ecr.eu-west-3.amazonaws.com/greencoop-dbt:latest
```

---