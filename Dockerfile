# Image applicative de l'API Supermarket Receipt.
# Build : docker build -t supermarket-api:dev .
# Run   : docker run --rm -p 127.0.0.1:8000:8000 supermarket-api:dev
FROM python:3.13-slim

# uv est copié depuis son image officielle, à la même version que sur le poste.
COPY --from=ghcr.io/astral-sh/uv:0.13.6 /uv /bin/uv

WORKDIR /app

# Compiler le bytecode au build (démarrage plus rapide, aucune écriture au runtime),
# copier les fichiers plutôt que les lier, et ne jamais télécharger d'autre Python.
ENV UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_DOWNLOADS=never

# 1) Dépendances seules : cette couche ne change que si pyproject.toml ou uv.lock change.
#    Le .venv est créé ici, dans l'image, par uv sync (celui du poste est exclu par .dockerignore).
COPY pyproject.toml uv.lock ./
RUN uv sync --locked --no-dev --no-install-project

# 2) Code de l'application : change souvent, donc copié en dernier.
COPY src ./src
RUN uv sync --locked --no-dev --no-editable

# Exécuter l'API avec un utilisateur sans privilèges.
RUN useradd --no-create-home --uid 10001 app
USER app

ENV PATH="/app/.venv/bin:$PATH"
EXPOSE 8000

# 0.0.0.0 : écouter sur toutes les interfaces du conteneur, sinon le port publié ne répond pas.
# Sans DATABASE_URL, l'API sert le catalogue par défaut du code.
CMD ["uvicorn", "supermarket_receipt_api.main:app", "--host", "0.0.0.0", "--port", "8000"]
