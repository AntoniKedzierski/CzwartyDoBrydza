# syntax=docker/dockerfile:1

FROM node:22-alpine AS client
WORKDIR /src
COPY Cdb.WebClient/package.json Cdb.WebClient/package-lock.json ./
RUN npm ci
COPY Cdb.WebClient/ ./
RUN npm run build

# Debian 12 has an older glibc than the Ubuntu under aspnet:10.0, so the library loads there. The tests run here because this is the only
# place where the engine is built for Linux.
FROM rust:1-bookworm AS engine
WORKDIR /src
COPY Cdb.Engine/ ./
RUN cargo test --release --locked && cargo build --release --locked

FROM mcr.microsoft.com/dotnet/sdk:10.0 AS server
WORKDIR /src
COPY Cdb.Server/Cdb.Server.csproj Cdb.Server/
COPY Cdb.EngineStructure/Cdb.EngineStructure.csproj Cdb.EngineStructure/
COPY Cdb.EngineNative/Cdb.EngineNative.csproj Cdb.EngineNative/
RUN dotnet restore Cdb.Server/Cdb.Server.csproj -p:SkipSpaBuild=true
COPY Cdb.EngineStructure/ Cdb.EngineStructure/
COPY Cdb.EngineNative/ Cdb.EngineNative/
COPY Cdb.Server/ Cdb.Server/
COPY Cdb.Engine/vendor/dds/LICENSE Cdb.Engine/vendor/dds/
COPY --from=engine /src/target/release/libcdb_engine.so Cdb.Engine/target/release/
COPY --from=client /src/dist/ Cdb.WebClient/dist/
RUN dotnet publish Cdb.Server/Cdb.Server.csproj -c Release -o /app --no-restore -p:SkipSpaBuild=true -p:SkipEngineBuild=true

FROM mcr.microsoft.com/dotnet/aspnet:10.0
RUN apt-get update && apt-get install -y --no-install-recommends curl && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=server /app ./
ENV ASPNETCORE_HTTP_PORTS=8080
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=3 CMD curl -fsS http://localhost:8080/healthz || exit 1
USER $APP_UID
ENTRYPOINT ["dotnet", "Cdb.Server.dll"]
