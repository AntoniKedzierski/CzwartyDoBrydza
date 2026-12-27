# syntax=docker/dockerfile:1

FROM node:22-alpine AS client
WORKDIR /src
COPY Cdb.WebClient/package.json Cdb.WebClient/package-lock.json ./
RUN npm ci
COPY Cdb.WebClient/ ./
RUN npm run build

FROM mcr.microsoft.com/dotnet/sdk:10.0 AS server
WORKDIR /src
COPY Cdb.Server/Cdb.Server.csproj Cdb.Server/
COPY Cdb.EngineContract/Cdb.EngineContract.csproj Cdb.EngineContract/
COPY Cdb.EngineLegacy/Cdb.EngineLegacy.csproj Cdb.EngineLegacy/
COPY Model/Model.csproj Model/
RUN dotnet restore Cdb.Server/Cdb.Server.csproj -p:SkipSpaBuild=true
COPY Model/ Model/
COPY Cdb.EngineContract/ Cdb.EngineContract/
COPY Cdb.EngineLegacy/ Cdb.EngineLegacy/
COPY Cdb.Server/ Cdb.Server/
COPY Cdb.DoubleDummySolver/solver-libs/ Cdb.DoubleDummySolver/solver-libs/
COPY --from=client /src/dist/ Cdb.WebClient/dist/
RUN dotnet publish Cdb.Server/Cdb.Server.csproj -c Release -o /app --no-restore -p:SkipSpaBuild=true

FROM mcr.microsoft.com/dotnet/aspnet:10.0
RUN apt-get update && apt-get install -y --no-install-recommends curl && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=server /app ./
ENV ASPNETCORE_HTTP_PORTS=8080
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=3 CMD curl -fsS http://localhost:8080/healthz || exit 1
USER $APP_UID
ENTRYPOINT ["dotnet", "Cdb.Server.dll"]
