# Supermarket Receipt API

API de caisse pédagogique (module *Usine logicielle & CI/CD*, MIRA Bachelor 3 CLIC) : elle reçoit un
panier en JSON et renvoie le ticket calculé, avec les promotions du magasin. Le projet sert de fil
rouge pour les tests, la CI GitHub Actions, la conteneurisation et le déploiement.

La référence fonctionnelle est le [contrat](docs/contrat.md) : catalogue, règles de calcul et
format HTTP.

## Structure

```text
.
├── src/supermarket_receipt_api/
│   ├── main.py          Application FastAPI et routes HTTP
│   ├── schemas.py       Modèles Pydantic du panier et du ticket
│   ├── checkout.py      Moteur de caisse : catalogue, remises, ticket
│   ├── catalog_db.py    Lecture du catalogue dans PostgreSQL
│   └── __main__.py      Lancement local (python -m supermarket_receipt_api)
├── tests/
│   ├── unit/            Tests des fonctions métier et du catalogue
│   └── integration/     Tests HTTP (TestClient) et démarrage du catalogue
├── db/init.sql          Création et remplissage de la table products
├── scripts/verify-image.sh  Vérification d'une image contre un PostgreSQL temporaire
├── docs/contrat.md      Contrat fonctionnel
├── Dockerfile           Image applicative
├── .dockerignore        Fichiers exclus du contexte de build
└── .github/
    ├── workflows/ci.yml         Pipeline CI
    └── actions/preparer/        Action composite : Python 3.13 + uv + dépendances
```

## Prérequis

- Python 3.13 et [uv](https://docs.astral.sh/uv/)
- Docker (pour l'image et PostgreSQL)

## Lancer en local

```bash
uv sync --locked
uv run python -m supermarket_receipt_api
```

L'API écoute sur `http://127.0.0.1:8000`. Sans `DATABASE_URL`, elle utilise le catalogue par
défaut du code.

| Route | Rôle |
| --- | --- |
| `POST /checkout` | Calcule le ticket d'un panier `{"items": [{"product_id": ..., "quantity": ...}]}` |
| `GET /catalog` | Liste les produits, leurs prix et leurs promotions |
| `GET /health` | Sonde : `{"status": "ok"}` |
| `GET /version` | Version servie : `APP_VERSION`, ou `dev` par défaut |

La documentation interactive est disponible sur `http://127.0.0.1:8000/docs`.

## Tests et qualité

```bash
uv run ruff check .
uv run ruff format --check .
uv run pytest tests/unit tests/integration --cov=supermarket_receipt_api.checkout --cov-report=term-missing
```

Les tests ne démarrent pas PostgreSQL : laissez `DATABASE_URL` non définie.

## Docker

### Construire et lancer l'image

```bash
docker build -t supermarket-api:dev .
docker run -d --name supermarket-api-dev -p 127.0.0.1:8000:8000 supermarket-api:dev
```

Envoyer un panier :

```bash
curl -s -X POST http://127.0.0.1:8000/checkout \
  -H 'Content-Type: application/json' \
  -d '{"items":[{"product_id":"toothbrush","quantity":3},{"product_id":"apples","quantity":500},{"product_id":"milk","quantity":2}]}'
```

Ticket attendu : brosses à dents 297 − 99 = 198, pommes 100 − 20 = 80, lait 200, soit un total de
**478 centimes** (119 centimes de remise).

Arrêter et supprimer le conteneur :

```bash
docker rm -f supermarket-api-dev
```

### Organisation du Dockerfile

- **Base** `python:3.13-slim`, avec `uv` copié depuis son image officielle (même version que sur
  le poste).
- **Dépendances d'abord** : `pyproject.toml` et `uv.lock` sont copiés seuls, puis
  `uv sync --locked --no-dev --no-install-project` crée le `.venv` de l'image.
- **Code ensuite** : `src/` est copié, puis le projet est installé.
- **Exécution** : utilisateur non root, port 8000, uvicorn sur `0.0.0.0` (sur `127.0.0.1`, le port
  publié ne répondrait pas).

Cet ordre exploite le cache de Docker : une modification du code ne relance que
`COPY src ./src` et les étapes suivantes ; une modification de `pyproject.toml` relance aussi
l'installation des dépendances. Le `.venv` du poste est exclu par `.dockerignore`.

### Avec PostgreSQL

Quand `DATABASE_URL` est définie, l'API lit les produits dans la table `products` au démarrage
(une base injoignable arrête le démarrage). Un prix modifié en base n'est pris en compte qu'au
redémarrage de l'API.

```bash
docker network create supermarket-j3
docker volume create supermarket-j3-data
docker run -d --name supermarket-j3-db --network supermarket-j3 --network-alias db \
  -e POSTGRES_USER=supermarket -e POSTGRES_PASSWORD=td-local -e POSTGRES_DB=supermarket \
  -v supermarket-j3-data:/var/lib/postgresql/data \
  -v "$PWD/db/init.sql:/docker-entrypoint-initdb.d/init.sql:ro" postgres:17
docker run -d --name supermarket-j3-api --network supermarket-j3 -p 127.0.0.1:8000:8000 \
  -e DATABASE_URL=postgresql://supermarket:td-local@db:5432/supermarket \
  supermarket-api:dev
```

Les identifiants ci-dessus sont ceux du TD, pour un usage local uniquement.

Pour vérifier une image contre une base temporaire :

```bash
bash scripts/verify-image.sh supermarket-api:dev
```

## Intégration continue

Le workflow [`ci.yml`](.github/workflows/ci.yml) tourne sur chaque pull request et sur chaque push
sur `main` :

- **checks** : matrice `lint`, `format` et `tests` (unitaires et HTTP), qui s'exécutent
  indépendamment. Le job `tests` publie le rapport de couverture HTML (`coverage-report`).
- **build** : après la réussite de `checks`, construit le paquet avec `uv build` et publie `dist/`.

La préparation de Python et des dépendances est partagée dans l'action composite
`.github/actions/preparer`. Les changements limités aux fichiers Markdown ne déclenchent pas la CI.

## Licence

Code d'origine : *Supermarket Receipt* kata d'Emily Bache, sous licence MIT
(voir [LICENSES/SupermarketReceipt-MIT.txt](LICENSES/SupermarketReceipt-MIT.txt)).
