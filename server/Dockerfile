# Compila a API e o worker em executáveis nativos e os coloca numa imagem pequena.
# O contexto de build é a raiz do repositório (por causa do workspace Dart).
FROM dart:stable AS build
WORKDIR /src
COPY pubspec.yaml ./
COPY packages/engine/pubspec.yaml packages/engine/
COPY server/pubspec.yaml server/
RUN dart pub get
COPY packages/engine packages/engine
COPY server server
RUN dart pub get --offline \
 && mkdir -p /out \
 && dart compile exe server/bin/api.dart -o /out/api \
 && dart compile exe server/bin/worker.dart -o /out/worker

FROM scratch
COPY --from=build /runtime/ /
COPY --from=build /out/ /app/bin/
COPY server/migrations /app/migrations
WORKDIR /app
ENV MIGRATIONS_DIR=/app/migrations
