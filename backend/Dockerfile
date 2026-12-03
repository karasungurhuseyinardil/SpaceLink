# Build: docker build -t spacelink-api ./backend
FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
COPY global.json SpaceLink.sln ./
COPY src/SpaceLink.Domain/SpaceLink.Domain.csproj src/SpaceLink.Domain/
COPY src/SpaceLink.Application/SpaceLink.Application.csproj src/SpaceLink.Application/
COPY src/SpaceLink.Infrastructure/SpaceLink.Infrastructure.csproj src/SpaceLink.Infrastructure/
COPY src/SpaceLink.API/SpaceLink.API.csproj src/SpaceLink.API/
RUN dotnet restore src/SpaceLink.API/SpaceLink.API.csproj
COPY src/ src/
RUN dotnet publish src/SpaceLink.API/SpaceLink.API.csproj -c Release -o /app --no-restore

FROM mcr.microsoft.com/dotnet/aspnet:10.0 AS runtime
WORKDIR /app
ENV ASPNETCORE_URLS=http://+:8080 \
    ASPNETCORE_ENVIRONMENT=Production \
    DOTNET_gcServer=0
COPY --from=build /app .
USER $APP_UID
EXPOSE 8080
# Liveness: GET /health · Readiness (database): GET /health/ready — configure in the hosting platform.
ENTRYPOINT ["dotnet", "SpaceLink.API.dll"]
