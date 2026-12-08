# =========================================================================
#  new-clean-arch-api-blazor.ps1
#  Powered by David Vazquez Palestino
# =========================================================================

$ProjectName = Read-Host "Nombre del proyecto"
$startTime = Get-Date

# ============================================
# SELECCION DE BASE DE DATOS
# ============================================
$USE_SQLSERVER = $false
$USE_MYSQL = $false
$USE_POSTGRES = $false
$USE_ORACLE = $false

Write-Host ""
$dbInput = (Read-Host "¿Se usaran bases de datos relacionales? (S/N) [S]").Trim().ToUpper()
if ([string]::IsNullOrWhiteSpace($dbInput)) {
    $dbInput = "S"
}

if ($dbInput -eq 'S') {
    Write-Host ""
    Write-Host "Selecciona la bases de datos a usar "
    Write-Host "1) SQL Server"
    Write-Host "2) MySQL"
    Write-Host "3) PostgreSQL"
    Write-Host "4) Oracle"
    $DB_SELECTION = Read-Host "Ejemplo: 1,3 para SQL Server y PostgreSQL"

    # Parsear seleccion de DBs
    $DB_ARRAY = $DB_SELECTION -split ','
    foreach ($db in $DB_ARRAY) {
        switch ($db.Trim()) {
            '1' { $USE_SQLSERVER = $true }
            '2' { $USE_MYSQL = $true }
            '3' { $USE_POSTGRES = $true}
            '4' { $USE_ORACLE = $true }
        }
    }
}

# Pregunta si se usara RabbitMQ
Write-Host ""
$rabbitMQInput = (Read-Host "Se usara RabbitMQ? (S/N) [S]").Trim().ToUpper()
if ([string]::IsNullOrWhiteSpace($rabbitMQInput)) {
    $rabbitMQInput = "S"
}
$USE_RABBITMQ = $rabbitMQInput -eq 'S'

# Pregunta si se usara MongoDB
Write-Host ""
$mongoInput = (Read-Host "Se usara MongoDB? (S/N) [S]").Trim().ToUpper()
if ([string]::IsNullOrWhiteSpace($mongoInput)) {
    $mongoInput = "S"
}
$USE_MONGO = $mongoInput -eq 'S'

# Pregunta si se usara Redis
Write-Host ""
$redisInput = (Read-Host "Se usara Redis? (S/N) [S]").Trim().ToUpper()
if ([string]::IsNullOrWhiteSpace($redisInput)) {
    $redisInput = "S"
}
$USE_REDIS = $redisInput -eq 'S'

# Pregunta si se consumiran APIs externas
Write-Host ""
$externalApisInput = (Read-Host "¿Se consumiran APIs externas o Servicios Web? (S/N) [S]").Trim().ToUpper()
if ([string]::IsNullOrWhiteSpace($externalApisInput)) {
    $externalApisInput = "S"
}
$USE_EXTERNAL_APIS = $externalApisInput -eq 'S'

# Pregunta si se usara Azure Key Vault
Write-Host ""
$keyVaultInput = (Read-Host "Se usara Azure Key Vault? (S/N) [S]").Trim().ToUpper()
if ([string]::IsNullOrWhiteSpace($keyVaultInput)) {
    $keyVaultInput = "S"
}
$USE_KEYVAULT = $keyVaultInput -eq 'S'

# Pregunta si se agregara frontend Blazor
Write-Host ""
$frontendInput = (Read-Host "¿Agregar frontend Blazor WebAssembly? (S/N) [S]").Trim().ToUpper()
if ([string]::IsNullOrWhiteSpace($frontendInput)) {
    $frontendInput = "S"
}
$USE_FRONTEND = $frontendInput -eq 'S'

# =========================
# COMPUTE PORTS (deterministic per project name)
# =========================
function Get-DeterministicPort {
    param(
        [string]$Name,
        [int]$Base,
        [int]$Range = 1000
    )
    $hash = 0
    foreach ($c in $Name.ToCharArray()) {
        $hash = ($hash * 31 + [int]$c)
        $hash = $hash -band 0x7FFFFFFF
    }
    return $Base + ($hash % $Range)
}

$HttpPort  = Get-DeterministicPort -Name $ProjectName -Base 5000 -Range 1000
$HttpsPort = Get-DeterministicPort -Name $ProjectName -Base 7000 -Range 1000
$DockerBasePort = Get-DeterministicPort -Name $ProjectName -Base 8000 -Range 990
$DockerPort1 = $DockerBasePort
$DockerPort2 = $DockerBasePort + 1
$DockerPort3 = $DockerBasePort + 2
$DockerPort4 = $DockerBasePort + 3

Write-Host "Creating Clean Architecture solution: $ProjectName"
Write-Host "  HTTP  -> http://localhost:$HttpPort"
Write-Host "  HTTPS -> https://localhost:$HttpsPort"
Write-Host "  Docker host ports -> $DockerPort1, $DockerPort2, $DockerPort3, $DockerPort4"
if ($USE_FRONTEND) {
    Write-Host "  Frontend Blazor WebAssembly -> incluido"
}

# Root
New-Item -ItemType Directory -Path $ProjectName
Set-Location $ProjectName

# Skills folder (root)
New-Item -ItemType Directory -Path "skills" -Force | Out-Null

# Solution
dotnet new sln -n "$ProjectName"

# Folders
New-Item -ItemType Directory -Path "src"
New-Item -ItemType Directory -Path "tests"

$backendRoot = "src/Backend"
$sharedRoot = "$backendRoot/Shared"
$frontendRoot = "src/Frontend"

# =========================
# CREATE PROJECTS
# =========================

# SHARED - codigo comun (Domain, Application/Models, Application/Validators, Application/Abstractions)
New-Item -ItemType Directory -Path "$sharedRoot" -Force | Out-Null

# Entities (capa central: reglas de negocio de empresa) - COMPARTIDO
dotnet new classlib -n "$ProjectName.Domain" -o "$sharedRoot/Domain"

# Application sub-projects - COMPARTIDOS
dotnet new classlib -n "$ProjectName.Abstractions" -o "$sharedRoot/Application/Abstractions"
dotnet new classlib -n "$ProjectName.Models" -o "$sharedRoot/Application/Models"
dotnet new classlib -n "$ProjectName.Validators" -o "$sharedRoot/Application/Validators"

# BACKEND
New-Item -ItemType Directory -Path "$backendRoot" -Force | Out-Null

# API host (Frameworks & Drivers)
dotnet new web -n "$ProjectName.WebApi" -o "$backendRoot/Api/WebApi"

# Application sub-projects (reglas de aplicación, separate projects) en backend
dotnet new classlib -n "$ProjectName.Commands" -o "$backendRoot/Application/Commands"
dotnet new classlib -n "$ProjectName.Queries" -o "$backendRoot/Application/Queries"

# Interface Adapters (controllers y gateways)
dotnet new classlib -n "$ProjectName.Controllers" -o "$backendRoot/Api/Controllers"

# IoC Project (composición raíz, Frameworks & Drivers)
dotnet new classlib -n "$ProjectName.IoC" -o "$backendRoot/Infrastructure/IoC"

# Frameworks & Drivers: bases de datos
if ($USE_SQLSERVER -or $USE_MYSQL -or $USE_POSTGRES -or $USE_ORACLE -or $USE_MONGO) {
    New-Item -ItemType Directory -Path "$backendRoot/Infrastructure/DataBases" -Force
}

if ($USE_SQLSERVER) {
    dotnet new classlib -n "$ProjectName.SqlServer" -o "$backendRoot/Infrastructure/DataBases/SQLServer"
}
if ($USE_MYSQL) {
    dotnet new classlib -n "$ProjectName.MySql" -o "$backendRoot/Infrastructure/DataBases/MySQL"
}
if ($USE_POSTGRES) {
    dotnet new classlib -n "$ProjectName.PostgreSql" -o "$backendRoot/Infrastructure/DataBases/PostgreSQL"
}
if ($USE_ORACLE) {
    dotnet new classlib -n "$ProjectName.Oracle" -o "$backendRoot/Infrastructure/DataBases/Oracle"
}
if ($USE_MONGO) {
    dotnet new classlib -n "$ProjectName.MongoDb" -o "$backendRoot/Infrastructure/DataBases/MongoDB"
}

if ($USE_RABBITMQ) {
    New-Item -ItemType Directory -Path "$backendRoot/Infrastructure/Messaging" -Force -ErrorAction SilentlyContinue
    dotnet new classlib -n "$ProjectName.RabbitMQ" -o "$backendRoot/Infrastructure/Messaging/RabbitMQ"
}

if ($USE_EXTERNAL_APIS) {
    dotnet new classlib -n "$ProjectName.WebApis" -o "$backendRoot/Infrastructure/WebApis"
}

if ($USE_REDIS) {
    dotnet new classlib -n "$ProjectName.Redis" -o "$backendRoot/Infrastructure/Redis"
}

if ($USE_KEYVAULT) {
    dotnet new classlib -n "$ProjectName.KeyVault" -o "$backendRoot/Infrastructure/KeyVault"
}

# FRONTEND
if ($USE_FRONTEND) {
    New-Item -ItemType Directory -Path "$frontendRoot" -Force | Out-Null
    dotnet new blazorwasm -n "$ProjectName.Frontend" -o "$frontendRoot/Blazor"

    # Estructura de capas del frontend (Clean/Hexagonal)
    New-Item -ItemType Directory -Path "$frontendRoot/Blazor/Application/Viewmodels" -Force | Out-Null
    New-Item -ItemType Directory -Path "$frontendRoot/Blazor/Infrastructure/WebApis" -Force | Out-Null
    New-Item -ItemType Directory -Path "$frontendRoot/Blazor/Presentation/Views/Clients/Web/Mobile" -Force | Out-Null
    "" | Set-Content "$frontendRoot/Blazor/Application/Viewmodels/.gitkeep"
    "" | Set-Content "$frontendRoot/Blazor/Infrastructure/WebApis/.gitkeep"
    "" | Set-Content "$frontendRoot/Blazor/Presentation/Views/Clients/Web/Mobile/.gitkeep"
}

# Tests (xUnit.net v3)
$templateList = dotnet new list xunit3 2>&1 | Out-String
if ($templateList -notmatch "(?m)^\s*xunit3\b") {
    Write-Host "Instalando plantillas de xUnit.net v3 (xunit.v3.templates)..."
    dotnet new install xunit.v3.templates
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Fall� la instalaci�n de xunit.v3.templates. No se puede crear el proyecto de pruebas."
        exit 1
    }
}
dotnet new xunit3 -n "$ProjectName.UnitTests" -o "tests/UnitTests"
if ($LASTEXITCODE -ne 0 -or -not (Test-Path "tests/UnitTests")) {
    Write-Error "No se pudo crear el proyecto tests/UnitTests con la plantilla xunit3."
    exit 1
}

# Remove default Class1.cs files
Remove-Item "$sharedRoot/Domain/Class1.cs" -Force -ErrorAction SilentlyContinue
Remove-Item "$sharedRoot/Application/Abstractions/Class1.cs" -Force -ErrorAction SilentlyContinue
Remove-Item "$sharedRoot/Application/Models/Class1.cs" -Force -ErrorAction SilentlyContinue
Remove-Item "$sharedRoot/Application/Validators/Class1.cs" -Force -ErrorAction SilentlyContinue
Remove-Item "$backendRoot/Application/Commands/Class1.cs" -Force -ErrorAction SilentlyContinue
Remove-Item "$backendRoot/Application/Queries/Class1.cs" -Force -ErrorAction SilentlyContinue
Remove-Item "$backendRoot/Api/Controllers/Class1.cs" -Force -ErrorAction SilentlyContinue
Remove-Item "$backendRoot/Infrastructure/IoC/Class1.cs" -Force -ErrorAction SilentlyContinue
if ($USE_SQLSERVER) { Remove-Item "$backendRoot/Infrastructure/DataBases/SQLServer/Class1.cs" -Force -ErrorAction SilentlyContinue }
if ($USE_MYSQL) { Remove-Item "$backendRoot/Infrastructure/DataBases/MySQL/Class1.cs" -Force -ErrorAction SilentlyContinue }
if ($USE_POSTGRES) { Remove-Item "$backendRoot/Infrastructure/DataBases/PostgreSQL/Class1.cs" -Force -ErrorAction SilentlyContinue }
if ($USE_ORACLE) { Remove-Item "$backendRoot/Infrastructure/DataBases/Oracle/Class1.cs" -Force -ErrorAction SilentlyContinue }
if ($USE_MONGO) { Remove-Item "$backendRoot/Infrastructure/DataBases/MongoDB/Class1.cs" -Force -ErrorAction SilentlyContinue }
if ($USE_RABBITMQ) { Remove-Item "$backendRoot/Infrastructure/Messaging/RabbitMQ/Class1.cs" -Force -ErrorAction SilentlyContinue }
if ($USE_EXTERNAL_APIS) { Remove-Item "$backendRoot/Infrastructure/WebApis/Class1.cs" -Force -ErrorAction SilentlyContinue }
if ($USE_REDIS) { Remove-Item "$backendRoot/Infrastructure/Redis/Class1.cs" -Force -ErrorAction SilentlyContinue }
if ($USE_KEYVAULT) { Remove-Item "$backendRoot/Infrastructure/KeyVault/Class1.cs" -Force -ErrorAction SilentlyContinue }
Remove-Item "tests/UnitTests/Class1.cs" -Force -ErrorAction SilentlyContinue
Remove-Item "tests/UnitTests/UnitTest1.cs" -Force -ErrorAction SilentlyContinue

# Remove <Nullable>enable</Nullable> from every generated .csproj
Get-ChildItem -Path 'src','tests' -Recurse -Filter *.csproj | ForEach-Object {
    $c = Get-Content -Raw -Path $_.FullName
    $n = $c -replace '(?m)^[ \t]*<Nullable>\s*enable\s*</Nullable>[ \t]*\r?\n', ''
    if ($n -ne $c) { Set-Content -Path $_.FullName -Value $n -NoNewline }
}

# =========================
# ADD TO SOLUTION
# =========================

dotnet sln add $sharedRoot/Domain
dotnet sln add $sharedRoot/Application/Abstractions
dotnet sln add $sharedRoot/Application/Models
dotnet sln add $sharedRoot/Application/Validators
dotnet sln add $backendRoot/Api/WebApi
dotnet sln add $backendRoot/Application/Commands
dotnet sln add $backendRoot/Application/Queries
dotnet sln add $backendRoot/Api/Controllers
dotnet sln add $backendRoot/Infrastructure/IoC
dotnet sln add $backendRoot/Infrastructure/IoC
if ($USE_SQLSERVER) { dotnet sln add $backendRoot/Infrastructure/DataBases/SQLServer }
if ($USE_MYSQL) { dotnet sln add $backendRoot/Infrastructure/DataBases/MySQL }
if ($USE_POSTGRES) { dotnet sln add $backendRoot/Infrastructure/DataBases/PostgreSQL }
if ($USE_ORACLE) { dotnet sln add $backendRoot/Infrastructure/DataBases/Oracle }
if ($USE_MONGO) { dotnet sln add $backendRoot/Infrastructure/DataBases/MongoDB }
if ($USE_RABBITMQ) { dotnet sln add $backendRoot/Infrastructure/Messaging/RabbitMQ }
if ($USE_EXTERNAL_APIS) { dotnet sln add $backendRoot/Infrastructure/WebApis }
if ($USE_REDIS) { dotnet sln add $backendRoot/Infrastructure/Redis }
if ($USE_KEYVAULT) { dotnet sln add $backendRoot/Infrastructure/KeyVault }
if ($USE_FRONTEND) { dotnet sln add $frontendRoot/Blazor }
dotnet sln add tests/UnitTests

# =========================
# PROJECT REFERENCES
# =========================

# Shared references
dotnet add $sharedRoot/Application/Abstractions reference $sharedRoot/Domain
dotnet add $sharedRoot/Application/Abstractions reference $sharedRoot/Application/Models
dotnet add $sharedRoot/Application/Validators reference $sharedRoot/Domain
dotnet add $sharedRoot/Application/Validators reference $sharedRoot/Application/Models

# Backend Application sub-projects depend on Shared
dotnet add $backendRoot/Application/Commands reference $sharedRoot/Domain
dotnet add $backendRoot/Application/Commands reference $sharedRoot/Application/Abstractions
dotnet add $backendRoot/Application/Commands reference $sharedRoot/Application/Models
dotnet add $backendRoot/Application/Queries reference $sharedRoot/Domain
dotnet add $backendRoot/Application/Queries reference $sharedRoot/Application/Abstractions
dotnet add $backendRoot/Application/Queries reference $sharedRoot/Application/Models

# Controllers (Interface Adapters) depend on Application + Shared
dotnet add $backendRoot/Api/Controllers reference $sharedRoot/Domain
dotnet add $backendRoot/Api/Controllers reference $sharedRoot/Application/Abstractions
dotnet add $backendRoot/Api/Controllers reference $sharedRoot/Application/Models
dotnet add $backendRoot/Api/Controllers reference $backendRoot/Application/Commands
dotnet add $backendRoot/Api/Controllers reference $backendRoot/Application/Queries

# IoC depends on all Application projects + Shared + Controllers + Domain
dotnet add $backendRoot/Infrastructure/IoC reference $sharedRoot/Domain
dotnet add $backendRoot/Infrastructure/IoC reference $sharedRoot/Application/Abstractions
dotnet add $backendRoot/Infrastructure/IoC reference $sharedRoot/Application/Models
dotnet add $backendRoot/Infrastructure/IoC reference $sharedRoot/Application/Validators
dotnet add $backendRoot/Infrastructure/IoC reference $backendRoot/Application/Commands
dotnet add $backendRoot/Infrastructure/IoC reference $backendRoot/Application/Queries
dotnet add $backendRoot/Infrastructure/IoC reference $backendRoot/Api/Controllers

if ($USE_SQLSERVER) {
    dotnet add $backendRoot/Infrastructure/IoC reference $backendRoot/Infrastructure/DataBases/SQLServer
    dotnet add $backendRoot/Infrastructure/DataBases/SQLServer reference $sharedRoot/Domain
}
if ($USE_MYSQL) {
    dotnet add $backendRoot/Infrastructure/IoC reference $backendRoot/Infrastructure/DataBases/MySQL
    dotnet add $backendRoot/Infrastructure/DataBases/MySQL reference $sharedRoot/Domain
}
if ($USE_POSTGRES) {
    dotnet add $backendRoot/Infrastructure/IoC reference $backendRoot/Infrastructure/DataBases/PostgreSQL
    dotnet add $backendRoot/Infrastructure/DataBases/PostgreSQL reference $sharedRoot/Domain
}
if ($USE_ORACLE) {
    dotnet add $backendRoot/Infrastructure/IoC reference $backendRoot/Infrastructure/DataBases/Oracle
    dotnet add $backendRoot/Infrastructure/DataBases/Oracle reference $sharedRoot/Domain
}
if ($USE_MONGO) {
    dotnet add $backendRoot/Infrastructure/IoC reference $backendRoot/Infrastructure/DataBases/MongoDB
    dotnet add $backendRoot/Infrastructure/DataBases/MongoDB reference $sharedRoot/Domain
}
if ($USE_RABBITMQ) {
    dotnet add $backendRoot/Infrastructure/Messaging/RabbitMQ reference $sharedRoot/Domain
    dotnet add $backendRoot/Infrastructure/IoC reference $backendRoot/Infrastructure/Messaging/RabbitMQ
}
if ($USE_EXTERNAL_APIS) {
    dotnet add $backendRoot/Infrastructure/WebApis reference $sharedRoot/Domain
    dotnet add $backendRoot/Infrastructure/IoC reference $backendRoot/Infrastructure/WebApis
}
if ($USE_REDIS) {
    dotnet add $backendRoot/Infrastructure/IoC reference $backendRoot/Infrastructure/Redis
}
if ($USE_KEYVAULT) {
    dotnet add $backendRoot/Infrastructure/KeyVault reference $sharedRoot/Domain
    dotnet add $backendRoot/Infrastructure/IoC reference $backendRoot/Infrastructure/KeyVault
    if ($USE_SQLSERVER) {
        dotnet add $backendRoot/Infrastructure/DataBases/SQLServer reference $backendRoot/Infrastructure/KeyVault
    }
}

$applicationPortAdapters = @()
if ($USE_SQLSERVER) { $applicationPortAdapters += "$backendRoot/Infrastructure/DataBases/SQLServer" }
if ($USE_MYSQL) { $applicationPortAdapters += "$backendRoot/Infrastructure/DataBases/MySQL" }
if ($USE_POSTGRES) { $applicationPortAdapters += "$backendRoot/Infrastructure/DataBases/PostgreSQL" }
if ($USE_ORACLE) { $applicationPortAdapters += "$backendRoot/Infrastructure/DataBases/Oracle" }
if ($USE_MONGO) { $applicationPortAdapters += "$backendRoot/Infrastructure/DataBases/MongoDB" }
if ($USE_RABBITMQ) { $applicationPortAdapters += "$backendRoot/Infrastructure/Messaging/RabbitMQ" }
if ($USE_EXTERNAL_APIS) { $applicationPortAdapters += "$backendRoot/Infrastructure/WebApis" }
if ($USE_REDIS) { $applicationPortAdapters += "$backendRoot/Infrastructure/Redis" }
if ($USE_KEYVAULT) { $applicationPortAdapters += "$backendRoot/Infrastructure/KeyVault" }
foreach ($adapter in $applicationPortAdapters) {
    dotnet add $adapter reference $sharedRoot/Application/Abstractions
}

# API host depends on IoC
dotnet add $backendRoot/Api/WebApi reference $backendRoot/Infrastructure/IoC

# Frontend references Shared
if ($USE_FRONTEND) {
    dotnet add $frontendRoot/Blazor reference $sharedRoot/Domain
    dotnet add $frontendRoot/Blazor reference $sharedRoot/Application/Models
    dotnet add $frontendRoot/Blazor reference $sharedRoot/Application/Abstractions
}

# Tests
dotnet add tests/UnitTests reference $sharedRoot/Domain
dotnet add tests/UnitTests reference $sharedRoot/Application/Abstractions
dotnet add tests/UnitTests reference $sharedRoot/Application/Models
dotnet add tests/UnitTests reference $sharedRoot/Application/Validators
dotnet add tests/UnitTests reference $backendRoot/Application/Commands
dotnet add tests/UnitTests reference $backendRoot/Application/Queries

# =========================
# ADD PACKAGES
# =========================

# Shared packages
dotnet add $sharedRoot/Application/Validators package FluentValidation

# Backend Application sub-projects
dotnet add $backendRoot/Application/Commands package FluentValidation
dotnet add $backendRoot/Application/Queries package FluentValidation

# Controllers needs ASP.NET Core framework reference
$controllersCsproj = "$backendRoot/Api/Controllers/$ProjectName.Controllers.csproj"
[xml]$controllersXml = Get-Content $controllersCsproj
if (-not ($controllersXml.Project.ItemGroup | Where-Object { $_.FrameworkReference.Include -eq "Microsoft.AspNetCore.App" })) {
    $itemGroup = $controllersXml.CreateElement("ItemGroup")
    $frameworkRef = $controllersXml.CreateElement("FrameworkReference")
    $frameworkRef.SetAttribute("Include", "Microsoft.AspNetCore.App")
    $itemGroup.AppendChild($frameworkRef) | Out-Null
    $controllersXml.Project.AppendChild($itemGroup) | Out-Null
    $controllersXml.Save((Resolve-Path $controllersCsproj))
}

# IoC
dotnet add $backendRoot/Infrastructure/IoC package Microsoft.Extensions.DependencyInjection
dotnet add $backendRoot/Infrastructure/IoC package Microsoft.EntityFrameworkCore.Relational --version 11.0.0
dotnet add $backendRoot/Infrastructure/IoC package FluentValidation
if ($USE_REDIS) {
    dotnet add $backendRoot/Infrastructure/Redis package StackExchange.Redis
    dotnet add $backendRoot/Infrastructure/Redis package Microsoft.Extensions.Options
}

# Api: persistencia
if ($USE_SQLSERVER) {
    dotnet add $backendRoot/Infrastructure/DataBases/SQLServer package Microsoft.EntityFrameworkCore
    dotnet add $backendRoot/Infrastructure/DataBases/SQLServer package Microsoft.EntityFrameworkCore.SqlServer
    dotnet add $backendRoot/Infrastructure/DataBases/SQLServer package Dapper
    dotnet add $backendRoot/Infrastructure/DataBases/SQLServer package Microsoft.Extensions.Options.ConfigurationExtensions
    dotnet add $backendRoot/Infrastructure/DataBases/SQLServer package Serilog.AspNetCore
    dotnet add $backendRoot/Infrastructure/DataBases/SQLServer package Serilog.Sinks.MSSqlServer
}
if ($USE_MYSQL) {
    dotnet add $backendRoot/Infrastructure/DataBases/MySQL package Microsoft.EntityFrameworkCore
    dotnet add $backendRoot/Infrastructure/DataBases/MySQL package Pomelo.EntityFrameworkCore.MySql
    dotnet add $backendRoot/Infrastructure/DataBases/MySQL package Dapper
    dotnet add $backendRoot/Infrastructure/DataBases/MySQL package Microsoft.Extensions.Options.ConfigurationExtensions
}
if ($USE_POSTGRES) {
    dotnet add $backendRoot/Infrastructure/DataBases/PostgreSQL package Microsoft.EntityFrameworkCore --version 11.0.0
    dotnet add $backendRoot/Infrastructure/DataBases/PostgreSQL package Npgsql.EntityFrameworkCore.PostgreSQL
    dotnet add $backendRoot/Infrastructure/DataBases/PostgreSQL package Dapper
    dotnet add $backendRoot/Infrastructure/DataBases/PostgreSQL package Microsoft.Extensions.Options.ConfigurationExtensions
}
if ($USE_ORACLE) {
    dotnet add $backendRoot/Infrastructure/DataBases/Oracle package Microsoft.EntityFrameworkCore --version 11.0.0
    dotnet add $backendRoot/Infrastructure/DataBases/Oracle package Oracle.EntityFrameworkCore
    dotnet add $backendRoot/Infrastructure/DataBases/Oracle package Dapper
    dotnet add $backendRoot/Infrastructure/DataBases/Oracle package Microsoft.Extensions.Options.ConfigurationExtensions
}
if ($USE_MONGO) {
    dotnet add $backendRoot/Infrastructure/DataBases/MongoDB package MongoDB.Driver
    dotnet add $backendRoot/Infrastructure/DataBases/MongoDB package Microsoft.Extensions.Options.ConfigurationExtensions
}

if ($USE_RABBITMQ) {
    dotnet add $backendRoot/Infrastructure/Messaging/RabbitMQ package RabbitMQ.Client
}

# External Services (gateways)
if ($USE_EXTERNAL_APIS) {
}

# Azure Key Vault
if ($USE_KEYVAULT) {
    dotnet add $backendRoot/Infrastructure/KeyVault package Azure.Identity
    dotnet add $backendRoot/Infrastructure/KeyVault package Azure.Security.KeyVault.Secrets
    dotnet add $backendRoot/Infrastructure/KeyVault package Microsoft.Extensions.Options
}

# API host
dotnet add $backendRoot/Api/WebApi package Scalar.AspNetCore
dotnet add $backendRoot/Api/WebApi package Swashbuckle.AspNetCore

# Frontend packages
if ($USE_FRONTEND) {
    dotnet add $frontendRoot/Blazor package FluentValidation
}

# Tests
dotnet add tests/UnitTests package FluentAssertions

# =========================
# CREATE BASE FOLDERS
# =========================

# Shared structure
New-Item -ItemType Directory -Path "$sharedRoot/Domain/Entities" -Force | Out-Null
New-Item -ItemType Directory -Path "$sharedRoot/Domain/ValueObjects" -Force | Out-Null
New-Item -ItemType Directory -Path "$sharedRoot/Domain/Enums" -Force | Out-Null
New-Item -ItemType Directory -Path "$sharedRoot/Domain/Interfaces" -Force | Out-Null
New-Item -ItemType Directory -Path "$sharedRoot/Application/Abstractions/Shared" -Force | Out-Null
New-Item -ItemType Directory -Path "$sharedRoot/Application/Abstractions/Caching" -Force | Out-Null
New-Item -ItemType Directory -Path "$backendRoot/Infrastructure/DataBases/Options" -Force | Out-Null

"" | Set-Content "$sharedRoot/Domain/Entities/.gitkeep"
"" | Set-Content "$sharedRoot/Domain/ValueObjects/.gitkeep"
"" | Set-Content "$sharedRoot/Domain/Enums/.gitkeep"
"" | Set-Content "$sharedRoot/Domain/Interfaces/.gitkeep"

# API host structure
New-Item -ItemType Directory -Path "$backendRoot/Api/WebApi/Middleware" -Force
New-Item -ItemType Directory -Path "$backendRoot/Api/WebApi/Configurations" -Force
New-Item -ItemType Directory -Path "$backendRoot/Api/WebApi/Properties" -Force

# launchSettings.json
@"
{
  "`$schema": "https://json.schemastore.org/launchsettings.json",
  "profiles": {
    "http": {
      "commandName": "Project",
      "launchBrowser": true,
      "launchUrl": "swagger",
      "applicationUrl": "http://localhost:$HttpPort",
      "environmentVariables": {
        "ASPNETCORE_ENVIRONMENT": "Development"
      }
    },
    "https": {
      "commandName": "Project",
      "launchBrowser": true,
      "launchUrl": "swagger",
      "applicationUrl": "https://localhost:$HttpsPort;http://localhost:$HttpPort",
      "environmentVariables": {
        "ASPNETCORE_ENVIRONMENT": "Development"
      }
    }
  }
}
"@ | Set-Content "$backendRoot/Api/WebApi/Properties/launchSettings.json"

# appsettings.json
@"
{
    "EnvironmentOptions": {
        "EnvironmentName": "Production"
    }
}
"@ | Set-Content "$backendRoot/Api/WebApi/appsettings.json"

# appsettings.Development.json
$dataBaseOptionsDevList = @()
if ($USE_SQLSERVER) { $dataBaseOptionsDevList += '        "SQLServer": { "Server": null, "Database": null, "User": null, "Password": null, "Port": 1433 }' }
if ($USE_MYSQL) { $dataBaseOptionsDevList += '        "MySql": { "Server": null, "Database": null, "User": null, "Password": null, "Port": 3306 }' }
if ($USE_POSTGRES) { $dataBaseOptionsDevList += '        "PostgreSql": { "Server": null, "Database": null, "User": null, "Password": null, "Port": 5432 }' }
if ($USE_ORACLE) { $dataBaseOptionsDevList += '        "Oracle": { "Server": null, "Database": null, "User": null, "Password": null, "Port": 1521 }' }
if ($USE_MONGO) { $dataBaseOptionsDevList += '        "MongoDb": { "Server": null, "Database": null, "User": null, "Password": null, "Port": 27017 }' }
$dataBaseOptionsDev = $dataBaseOptionsDevList -join ",`r`n"

$devAppSettings = @"
{
    "DatabaseConnection": {
$dataBaseOptionsDev
    },
    "JwtOptions": {
        "SecurityKey": "1234567890ABCDEFGHIJKLMN�OPQRSTU",
        "ValidIssuer": "empresa",
        "ValidAudience": "empresa",
        "ExpireInMinutes": 1440
    }$(if($USE_REDIS){",`n    `"RedisOptions`": {`n        `"ConnectionRedis`": `"[Server],password=[Password]`",`n        `"Environment`": `"Development`",`n        `"DiasCache`": 1`n    }"})$(if($USE_KEYVAULT){",`n    `"KeyVaultOptions`": {`n        `"ClientID`": `"`",`n        `"KeyVaultName`": `"`",`n        `"SecretName`": `"`"`n    }"}),
    "AllowedHosts": "*",
    "Serilog": {
        "MinimumLevel": {
            "Default": "Warning",
            "Override": {
                "Microsoft": "Warning",
                "System": "Warning",
                "$ProjectName": "Information"
            }
        }
    }
}
"@
$devAppSettings | Set-Content "$backendRoot/Api/WebApi/appsettings.Development.json"

# appsettings.Production.json
$dataBaseOptionsProdList = @()
if ($USE_SQLSERVER) { $dataBaseOptionsProdList += '        "SQLServer": { "Server": null, "Database": null, "User": null, "Password": null, "Port": 1433 }' }
if ($USE_MYSQL) { $dataBaseOptionsProdList += '        "MySql": { "Server": null, "Database": null, "User": null, "Password": null, "Port": 3306 }' }
if ($USE_POSTGRES) { $dataBaseOptionsProdList += '        "PostgreSql": { "Server": null, "Database": null, "User": null, "Password": null, "Port": 5432 }' }
if ($USE_ORACLE) { $dataBaseOptionsProdList += '        "Oracle": { "Server": null, "Database": null, "User": null, "Password": null, "Port": 1521 }' }
if ($USE_MONGO) { $dataBaseOptionsProdList += '        "MongoDb": { "Server": null, "Database": null, "User": null, "Password": null, "Port": 27017 }' }
$dataBaseOptionsProd = $dataBaseOptionsProdList -join ",`r`n"

$prodAppSettings = @"
{
    "DatabaseConnection": {
$dataBaseOptionsProd
    },
    "JwtOptions": {
        "SecurityKey": "1234567890ABCDEFGHIJKLMN�OPQRSTU",
        "ValidIssuer": "empresa",
        "ValidAudience": "empresa",
        "ExpireInMinutes": 1440
    }$(if($USE_REDIS){",`n    `"RedisOptions`": {`n        `"ConnectionRedis`": `"[Server],password=[Password]`",`n        `"Environment`": `"Production`",`n        `"DiasCache`": 1`n    }"})$(if($USE_KEYVAULT){",`n    `"KeyVaultOptions`": {`n        `"ClientID`": `"`",`n        `"KeyVaultName`": `"`",`n        `"SecretName`": `"`"`n    }"}),
    "AllowedHosts": "*",
    "Serilog": {
        "MinimumLevel": {
            "Default": "Warning",
            "Override": {
                "Microsoft": "Warning",
                "System": "Warning",
                "$ProjectName": "Information"
            }
        }
    }
}
"@
$prodAppSettings | Set-Content "$backendRoot/Api/WebApi/appsettings.Production.json"

# CREATE BASIC FILES
# =========================

# RegisterServices class in Abstractions Project (Shared)
New-Item -ItemType Directory -Path "$sharedRoot/Application/Abstractions/Shared" -Force | Out-Null
@"
using System;
using System.Collections.Generic;
using System.Reflection;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;

namespace $ProjectName.Abstractions.Shared
{
    public static class RegisterServices
    {
        public static IServiceCollection AddServicesFromAssembly(this IServiceCollection services,
            Assembly assembly,
            Func<Type, bool> filter = null,
            Action<string> logTo = null,
            bool onlyClass = false,
            ServiceLifetime lifetime = ServiceLifetime.Scoped)
        {
            if (services == null) { throw new ArgumentNullException(nameof(services)); }
            if (assembly == null) { throw new ArgumentNullException(nameof(assembly)); }

            string assemblyName = assembly.GetName().Name ?? assembly.ManifestModule.Name;

            bool IsCandidate(Type type)
            {
                if (type == null) { return false; }
                if (type.IsClass == false || type.IsAbstract) { return false; }
                if (type.GetMethod("<Clone>$", BindingFlags.Instance | BindingFlags.Public | BindingFlags.NonPublic) is not null) { return false; }
                string fullName = type.FullName;
                if (string.IsNullOrWhiteSpace(fullName)) { return false; }
                if (fullName.Contains("+<") || fullName.Contains("+>") || fullName.Contains("<") || fullName.Contains(">") || fullName.Contains("<>")) { return false; }
                if (fullName.Contains("Microsoft") || fullName.Contains("System.Runtime")) { return false; }
                if (filter is not null && filter(type) == false) { return false; }
                return true;
            }

            List<Type> types = assembly.GetTypes().Where(IsCandidate).ToList();

            foreach (Type type in types)
            {
                if (onlyClass)
                {
                    services.TryAdd(new ServiceDescriptor(type, type, lifetime));
                    logTo?.Invoke($"Registrado => {type.Name}");
                }
                else
                {
                    Type[] interfaces = type.GetInterfaces().Where(p => p.FullName.Contains("IEnumerable") == false).ToArray();
                    foreach (Type service in interfaces)
                    {
                        services.TryAdd(new ServiceDescriptor(service, type, lifetime));
                        logTo?.Invoke($"Registrado => {type.Name}:{service.Name}");
                    }
                }
            }

            logTo?.Invoke(types.Count == 0
                ? $"No se encontraron tipos en el ensamblado {assemblyName} que coincidan con los criterios."
                : $"Se encontraron {types.Count} tipos en el ensamblado {assemblyName}.");

            return services;
        }

        public static IServiceCollection AddServicesFromAssemblies(this IServiceCollection services,
            IEnumerable<Assembly> assemblies,
            Func<Type, bool> filter = null,
            Action<string> logTo = null,
            ServiceLifetime lifetime = ServiceLifetime.Scoped)
        {
            if (services == null) { throw new ArgumentNullException(nameof(services)); }
            foreach (Assembly assembly in assemblies) {
                services.AddServicesFromAssembly(assembly, filter, logTo, false, lifetime);
            }
            return services;
        }

        public static IServiceCollection AddServicesCurrentAssembly(this IServiceCollection services,
            Func<Type, bool> filter = null,
            Action<string> logTo = null,
            bool onlyClass = false,
            ServiceLifetime lifetime = ServiceLifetime.Scoped)
        {
            if (services == null) { throw new ArgumentNullException(nameof(services)); }
            Assembly callingAssembly = Assembly.GetCallingAssembly();
            return services.AddServicesFromAssembly(callingAssembly, filter, logTo, onlyClass, lifetime);
        }

        public static IServiceCollection AddAbstractions(this IServiceCollection services)
        {
            return services.AddServicesFromAssembly(typeof(RegisterServices).Assembly);
        }
    }
}
"@ | Set-Content "$sharedRoot/Application/Abstractions/Shared/RegisterServices.cs"

# DependencyContainer class in Commands Project (Backend)
@"
namespace $ProjectName.Commands
{
    public static class DependencyContainer
    {
        public static IServiceCollection AddCommands(this IServiceCollection services)
        {
            services.AddServicesCurrentAssembly();
            return services;
        }
    }
}
"@ | Set-Content "$backendRoot/Application/Commands/DependencyContainer.cs"

# GlobalUsings Commands
@"
global using System.Reflection;
global using $ProjectName.Abstractions.Shared;
global using Microsoft.Extensions.DependencyInjection;
"@ | Set-Content "$backendRoot/Application/Commands/GlobalUsings.cs"

# DependencyContainer class in Queries Project (Backend)
@"
namespace $ProjectName.Queries
{
    public static class DependencyContainer
    {
        public static IServiceCollection AddQueries(this IServiceCollection services)
        {
            services.AddServicesCurrentAssembly();
            return services;
        }
    }
}
"@ | Set-Content "$backendRoot/Application/Queries/DependencyContainer.cs"

# GlobalUsings Queries
@"
global using System.Reflection;
global using $ProjectName.Abstractions.Shared;
global using Microsoft.Extensions.DependencyInjection;
"@ | Set-Content "$backendRoot/Application/Queries/GlobalUsings.cs"

# DependencyContainer class in Validators Project (Shared)
@"
namespace $ProjectName.Validators
{
    public static class DependencyContainer
    {
        public static IServiceCollection AddValidators(this IServiceCollection services)
        {
             services.AddServicesCurrentAssembly(onlyClass: true);
             return services;
        }
    }
}
"@ | Set-Content "$sharedRoot/Application/Validators/DependencyContainer.cs"

# DependencyContainer class in Infrastructure Projects (Backend)
$sqlServerDependencyContainer = @"
namespace $ProjectName.SqlServer
{
    public static class DependencyContainer
    {
        public static IServiceCollection AddSqlServer(this IServiceCollection services, IConfiguration configuration)
        {
            services.Configure<DatabaseConnection>(configuration.GetSection(DatabaseConnection.SectionKey));
            services.AddServicesCurrentAssembly();
            services.ConfigureSerilog();
            return services;
        }
    }
}
"@

$sqlServerSerilogConfiguration = @"
namespace $ProjectName.SqlServer
{
    public static class SerilogConfiguration
    {
        public static IServiceCollection ConfigureSerilog(this IServiceCollection services)
        {
            services.AddSerilog((serviceProvider, configuration) =>
            {
                configuration.ReadFrom.Configuration(serviceProvider.GetRequiredService<IConfiguration>())
                             .Enrich.FromLogContext()
                             .Enrich.WithProperty("Application", "$ProjectName")
                             .WriteTo.Console(outputTemplate: "[{Timestamp:HH:mm:ss} {Level:u3}] {SourceContext} {Message:lj}{NewLine}{Exception}");
            });
            return services;
        }
    }
}
"@

$mySqlDependencyContainer = @"
namespace $ProjectName.MySql
{
    public static class DependencyContainer
    {
        public static IServiceCollection AddMySql(this IServiceCollection services, IConfiguration configuration)
        {
            services.Configure<DatabaseConnection>(configuration.GetSection(DatabaseConnection.SectionKey));
            services.AddServicesCurrentAssembly();
            return services;
        }
    }
}
"@

$postgreSqlDependencyContainer = @"
namespace $ProjectName.PostgreSql
{
    public static class DependencyContainer
    {
        public static IServiceCollection AddPostgreSql(this IServiceCollection services, IConfiguration configuration)
        {
            services.Configure<DatabaseConnection>(configuration.GetSection(DatabaseConnection.SectionKey));
            services.AddServicesCurrentAssembly();
            return services;
        }
    }
}
"@

$oracleDependencyContainer = @"
namespace $ProjectName.Oracle
{
    public static class DependencyContainer
    {
        public static IServiceCollection AddOracle(this IServiceCollection services, IConfiguration configuration)
        {
            services.Configure<DatabaseConnection>(configuration.GetSection(DatabaseConnection.SectionKey));
            services.AddServicesCurrentAssembly();
            return services;
        }
    }
}
"@

$mongoDbDependencyContainer = @"
namespace $ProjectName.MongoDb
{
    public static class DependencyContainer
    {
        public static IServiceCollection AddMongoDb(this IServiceCollection services, IConfiguration configuration)
        {
            services.Configure<DatabaseConnection>(configuration.GetSection(DatabaseConnection.SectionKey));
            services.AddServicesCurrentAssembly();
            return services;
        }
    }
}
"@

$mongoDbGlobalUsings = @"
global using System.Reflection;
global using $ProjectName.Abstractions.Shared;
global using Microsoft.Extensions.Configuration;
global using Microsoft.Extensions.DependencyInjection;
global using $ProjectName.MongoDb.Models;
"@

if ($USE_SQLSERVER) {
    $sqlServerDependencyContainer | Set-Content "$backendRoot/Infrastructure/DataBases/SQLServer/DependencyContainer.cs"
    $sqlServerSerilogConfiguration | Set-Content "$backendRoot/Infrastructure/DataBases/SQLServer/SerilogConfiguration.cs"
    New-Item -ItemType Directory -Path "$backendRoot/Infrastructure/DataBases/SQLServer/Models" -Force | Out-Null
    @"
namespace $ProjectName.SqlServer.Models
{
    public sealed class DatabaseConnection
    {
        public const string SectionKey = "DatabaseConnection:SQLServer";
        public string User { get; set; }
        public string Password { get; set; }
        public int Port { get; set; } = 1433;
        public string Server { get; set; }
        public string Database { get; set; }
        public string ConnectionString => `$"Server={Server},{Port};Database={Database};User Id={User};Password={Password};MultipleActiveResultSets=true;encrypt=false;";
    }
}
"@ | Set-Content "$backendRoot/Infrastructure/DataBases/SQLServer/Models/DatabaseConnection.cs"
}
if ($USE_MYSQL) {
    $mySqlDependencyContainer | Set-Content "$backendRoot/Infrastructure/DataBases/MySQL/DependencyContainer.cs"
    New-Item -ItemType Directory -Path "$backendRoot/Infrastructure/DataBases/MySQL/Models" -Force | Out-Null
    @"
namespace $ProjectName.MySql.Models
{
    public sealed class DatabaseConnection
    {
        public const string SectionKey = "DatabaseConnection:MySql";
        public string User { get; set; }
        public string Password { get; set; }
        public int Port { get; set; } = 3306;
        public string Server { get; set; }
        public string Database { get; set; }
        public string ConnectionString => `$"Server={Server};Port={Port};Database={Database};User Id={User};Password={Password};";
    }
}
"@ | Set-Content "$backendRoot/Infrastructure/DataBases/MySQL/Models/DatabaseConnection.cs"
}
if ($USE_POSTGRES) {
    $postgreSqlDependencyContainer | Set-Content "$backendRoot/Infrastructure/DataBases/PostgreSQL/DependencyContainer.cs"
    New-Item -ItemType Directory -Path "$backendRoot/Infrastructure/DataBases/PostgreSQL/Models" -Force | Out-Null
    @"
namespace $ProjectName.PostgreSql.Models
{
    public sealed class DatabaseConnection
    {
        public const string SectionKey = "DatabaseConnection:PostgreSql";
        public string User { get; set; }
        public string Password { get; set; }
        public int Port { get; set; } = 5432;
        public string Server { get; set; }
        public string Database { get; set; }
        public string ConnectionString => `$"Host={Server};Port={Port};Database={Database};Username={User};Password={Password};";
    }
}
"@ | Set-Content "$backendRoot/Infrastructure/DataBases/PostgreSQL/Models/DatabaseConnection.cs"
}
if ($USE_ORACLE) {
    $oracleDependencyContainer | Set-Content "$backendRoot/Infrastructure/DataBases/Oracle/DependencyContainer.cs"
    New-Item -ItemType Directory -Path "$backendRoot/Infrastructure/DataBases/Oracle/Models" -Force | Out-Null
    @"
namespace $ProjectName.Oracle.Models
{
    public sealed class DatabaseConnection
    {
        public const string SectionKey = "DatabaseConnection:Oracle";
        public string User { get; set; }
        public string Password { get; set; }
        public int Port { get; set; } = 1521;
        public string Server { get; set; }
        public string Database { get; set; }
        public string ConnectionString => `$"Data Source=(DESCRIPTION=(ADDRESS=(PROTOCOL=TCP)(HOST={Server})(PORT={Port}))(CONNECT_DATA=(SERVICE_NAME={Database})));User Id={User};Password={Password};";
    }
}
"@ | Set-Content "$backendRoot/Infrastructure/DataBases/Oracle/Models/DatabaseConnection.cs"
}
if ($USE_MONGO) {
    $mongoDbDependencyContainer | Set-Content "$backendRoot/Infrastructure/DataBases/MongoDB/DependencyContainer.cs"
    $mongoDbGlobalUsings | Set-Content "$backendRoot/Infrastructure/DataBases/MongoDB/GlobalUsings.cs"
    New-Item -ItemType Directory -Path "$backendRoot/Infrastructure/DataBases/MongoDB/Models" -Force | Out-Null
    @"
namespace $ProjectName.MongoDb.Models
{
    public sealed class DatabaseConnection
    {
        public const string SectionKey = "DatabaseConnection:MongoDb";
        public string User { get; set; }
        public string Password { get; set; }
        public int Port { get; set; } = 27017;
        public string Server { get; set; }
        public string Database { get; set; }
        public string ConnectionString => `$"mongodb://{User}:{Password}@{Server}:{Port}/{Database}";
    }
}
"@ | Set-Content "$backendRoot/Infrastructure/DataBases/MongoDB/Models/DatabaseConnection.cs"
}

# DependencyContainer class in RabbitMQ Project (opcional)
$rabbitMqDependencyContainer = @"
namespace $ProjectName.RabbitMQ
{
    public static class DependencyContainer
    {
        public static IServiceCollection AddRabbitMq(this IServiceCollection services)
        {
            services.AddServicesCurrentAssembly();
            return services;
        }
    }
}
"@

$rabbitMqGlobalUsings = @"
global using System.Reflection;
global using $ProjectName.Abstractions.Shared;
global using Microsoft.Extensions.DependencyInjection;
"@

if ($USE_RABBITMQ) {
    $rabbitMqDependencyContainer | Set-Content "$backendRoot/Infrastructure/Messaging/RabbitMQ/DependencyContainer.cs"
    $rabbitMqGlobalUsings | Set-Content "$backendRoot/Infrastructure/Messaging/RabbitMQ/GlobalUsings.cs"
}

# DependencyContainer class in WebApis Project (opcional)
$webApisDependencyContainer = @"
namespace $ProjectName.WebApis
{
    public static class DependencyContainer
    {
        public static IServiceCollection AddWebApis(this IServiceCollection services)
        {
            services.AddServicesCurrentAssembly();
            return services;
        }
    }
}
"@

$webApisGlobalUsings = @"
global using System.Reflection;
global using $ProjectName.Abstractions.Shared;
global using Microsoft.Extensions.DependencyInjection;
"@

if ($USE_EXTERNAL_APIS) {
    $webApisDependencyContainer | Set-Content "$backendRoot/Infrastructure/WebApis/DependencyContainer.cs"
    $webApisGlobalUsings | Set-Content "$backendRoot/Infrastructure/WebApis/GlobalUsings.cs"
}

if ($USE_REDIS) {
    New-Item -ItemType Directory -Path "$backendRoot/Infrastructure/Redis/Options", "$sharedRoot/Application/Abstractions/Caching" -Force | Out-Null

    @"
global using System.Linq.Expressions;
global using System.Reflection;
global using System.Text.Json;
global using Microsoft.Extensions.DependencyInjection;
global using Microsoft.Extensions.Options;
global using StackExchange.Redis;
global using $ProjectName.Abstractions.Caching;
global using $ProjectName.Redis.Options;
"@ | Set-Content "$backendRoot/Infrastructure/Redis/GlobalUsings.cs"

    @"
namespace $ProjectName.Redis;

public static class DependencyContainer
{
    public static IServiceCollection AddRedisCache(this IServiceCollection services)
    {
        services.AddSingleton<IConnectionMultiplexer>(provider =>
        {
            RedisOptions options = provider.GetRequiredService<IOptions<RedisOptions>>().Value;
            ConfigurationOptions configuration = ConfigurationOptions.Parse(options.ConnectionRedis);
            configuration.ConnectRetry = 3;
            configuration.SyncTimeout = 10000;
            configuration.AbortOnConnectFail = true;
            configuration.KeepAlive = 180;
            return ConnectionMultiplexer.Connect(configuration);
        });
        services.AddSingleton<ICacheGateway, CacheGateway>();
        return services;
    }
}
"@ | Set-Content "$backendRoot/Infrastructure/Redis/DependencyContainer.cs"

    @"
namespace $ProjectName.Redis.Options;

public class RedisOptions
{
    public const string SectionKey = nameof(RedisOptions);
    public string ConnectionRedis { get; set; }
    public string Environment { get; set; }
    public int DiasCache { get; set; }
}
"@ | Set-Content "$backendRoot/Infrastructure/Redis/Options/RedisOptions.cs"

    @"
using System.Linq.Expressions;

namespace $ProjectName.Abstractions.Caching;

public interface ICacheGateway
{
    Task<T> GetOrSetAsync<T>(Expression<Func<Task<T>>> expression);
    Task InvalidateAsync(params Expression[] expressions);
}
"@ | Set-Content "$sharedRoot/Application/Abstractions/Caching/ICacheGateway.cs"

    $redisCacheGateway = @'
namespace __PROJECT_NAME__.Redis;

internal class CacheGateway : ICacheGateway
{
    private readonly IOptions<RedisOptions> RedisOptions;
    private readonly IDatabase DataBase;

    public CacheGateway(IOptions<RedisOptions> redisOptions, IConnectionMultiplexer connection)
    {
        RedisOptions = redisOptions;
        DataBase = connection.GetDatabase();
    }

    public async Task<T> GetOrSetAsync<T>(Expression<Func<Task<T>>> expression)
    {
        string fullKey = BuildKey(ExpressionConditionExtractor.BuildRedisKey(expression));
        RedisValue cached = await DataBase.StringGetAsync(fullKey);
        if (cached.HasValue)
        {
            return JsonSerializer.Deserialize<T>((string)cached);
        }

        T value = await expression.Compile()();
        if (IsNullOrEmpty(value)) { return value; }

        TimeSpan effectiveTtl = TimeSpan.FromDays(Math.Max(0, RedisOptions.Value.DiasCache));
        if (effectiveTtl > TimeSpan.Zero)
        {
            await DataBase.StringSetAsync(fullKey, JsonSerializer.Serialize(value), effectiveTtl);
        }
        return value;
    }

    public async Task InvalidateAsync(params Expression[] expressions)
    {
        if (expressions == null || expressions.Length == 0) { return; }

        IEnumerable<Task<bool>> tasks = expressions.OfType<LambdaExpression>()
            .Select(lambda => DataBase.KeyDeleteAsync(BuildKey(ExpressionConditionExtractor.BuildRedisKey(lambda))));
        await Task.WhenAll(tasks);
    }

    private static bool IsNullOrEmpty<T>(T value) => value switch
    {
        null => true,
        string text => string.IsNullOrWhiteSpace(text),
        System.Collections.IEnumerable enumerable => !enumerable.Cast<object>().Any(),
        _ => false
    };

    private string BuildKey(string key) => $"{RedisOptions.Value.Environment}|{key}";
}
'@
    $redisCacheGateway.Replace('__PROJECT_NAME__', $ProjectName) | Set-Content "$backendRoot/Infrastructure/Redis/CacheGateway.cs"

    $redisExpressionConditionExtractor = @'
namespace __PROJECT_NAME__.Redis;

public class ExpressionConditionExtractor : ExpressionVisitor
{
    public List<(string Property, string Operator, object Value)> Conditions { get; } = new();

    public static string BuildRedisKey(LambdaExpression expression, int pageNumber = 0)
    {
        List<string> keyParts = expression.ReturnType == typeof(bool)
            ? GetPredicateParts(expression)
            : GetMethodCallParts(expression);
        if (pageNumber > 0) { keyParts.Add($"Page:{pageNumber}"); }
        return string.Join(":", keyParts);
    }

    protected override Expression VisitBinary(BinaryExpression binaryExpression)
    {
        if (binaryExpression.Left is MemberExpression memberExpression)
        {
            Conditions.Add((memberExpression.Member.Name, binaryExpression.NodeType.ToString(), GetValue(binaryExpression.Right)));
        }
        return base.VisitBinary(binaryExpression);
    }

    protected override Expression VisitMethodCall(MethodCallExpression methodCallExpression)
    {
        if (methodCallExpression.Object is MemberExpression memberExpression)
        {
            object argumentValue = methodCallExpression.Arguments.Count > 0
                ? GetValue(methodCallExpression.Arguments[0]) : null;
            Conditions.Add((memberExpression.Member.Name, methodCallExpression.Method.Name, argumentValue));
        }
        return base.VisitMethodCall(methodCallExpression);
    }

    private static List<string> GetPredicateParts(LambdaExpression expression)
    {
        ExpressionConditionExtractor extractor = new();
        extractor.Visit(expression.Body);
        List<string> parts = extractor.Conditions.OrderBy(condition => condition.Property)
            .ThenBy(condition => condition.Operator)
            .Select(condition => $"{condition.Property}{NormalizeOperator(condition.Operator)}{FormatValue(condition.Value)}")
            .ToList();
        return parts.Count > 0 ? parts : new List<string> { "ALL" };
    }

    private static List<string> GetMethodCallParts(LambdaExpression expression)
    {
        MethodCallExpression methodCall = expression.Body switch
        {
            MethodCallExpression call => call,
            UnaryExpression { Operand: MethodCallExpression call } => call,
            _ => throw new ArgumentException("La expresion debe ser una llamada a un metodo o un predicado.")
        };
        List<string> parts = new()
        {
            methodCall.Method.DeclaringType == null ? "Unknown" : GetCleanTypeName(methodCall.Method.DeclaringType),
            methodCall.Method.Name,
            GetCleanTypeName(methodCall.Method.ReturnType)
        };
        parts.AddRange(methodCall.Arguments.Where(argument => argument.Type != typeof(CancellationToken))
            .Select(argument => FormatValue(GetValue(argument))));
        return parts;
    }

    private static string NormalizeOperator(string operatorName) => operatorName switch
    {
        "Equal" => "=",
        "NotEqual" => "!=",
        "GreaterThan" => ">",
        "GreaterThanOrEqual" => ">=",
        "LessThan" => "<",
        "LessThanOrEqual" => "<=",
        "StartsWith" => "^=",
        "EndsWith" => "=$",
        "Contains" => "*=",
        "In" => "IN",
        "NotIn" => "NOT IN",
        "IsNull" => "IS NULL",
        "IsNotNull" => "IS NOT NULL",
        "Between" => "BETWEEN",
        _ => operatorName
    };

    private static string GetCleanTypeName(Type type)
    {
        if (type == typeof(Task)) { return "Void"; }
        if (type.IsGenericType && type.GetGenericDefinition() == typeof(Task<>)) { return GetCleanTypeName(type.GetGenericArguments()[0]); }
        if (type.IsGenericType) {
            string typeName = type.Name.Split('`')[0];
            return $"{typeName}|{string.Join("|", type.GetGenericArguments().Select(GetCleanTypeName))}|";
        }
        return type.Name;
    }

    private static string FormatValue(object value) => value switch
    {
        null => "NULL",
        DateTime dateTime => dateTime.ToString("yyyy-MM-ddTHH:mm:ss"),
        bool boolean => boolean ? "1" : "0",
        string text => text,
        LambdaExpression lambda => BuildRedisKey(lambda),
        Dictionary<string, object> dictionary => string.Join(",", dictionary.Select(pair => $"{pair.Key}|{FormatValue(pair.Value)}")),
        System.Collections.IEnumerable enumerable => $"[{string.Join(",", enumerable.Cast<object>().Select(item => item?.ToString() ?? "NULL"))}]",
        _ => value.ToString()?.Trim()
    };

    private static object GetValue(Expression expression) => expression switch
    {
        ConstantExpression constant => constant.Value,
        MemberExpression member => EvaluateMemberExpression(member),
        UnaryExpression unary => EvaluateUnaryExpression(unary),
        MethodCallExpression methodCall => EvaluateExpression(methodCall),
        ParameterExpression parameter => parameter.Name,
        BinaryExpression binary => EvaluateExpression(binary),
        _ => null
    };

    private static object EvaluateMemberExpression(MemberExpression expression)
    {
        object result = Expression.Lambda(expression).Compile().DynamicInvoke();
        if (result is LambdaExpression) { return result; }
        return result != null && IsComplexType(result.GetType()) ? ExtractProperties(result) : result;
    }

    private static object EvaluateUnaryExpression(UnaryExpression expression)
    {
        try { return Expression.Lambda(expression).Compile().DynamicInvoke(); }
        catch { return GetValue(expression.Operand); }
    }

    private static object EvaluateExpression(Expression expression)
    {
        try { return Expression.Lambda(expression).Compile().DynamicInvoke(); }
        catch { return null; }
    }

    private static bool IsComplexType(Type type)
    {
        bool isSimple = type.IsPrimitive || type.IsEnum || type == typeof(string) || type == typeof(decimal)
            || type == typeof(DateTime) || type == typeof(DateTimeOffset) || type == typeof(TimeSpan) || type == typeof(Guid);
        return !isSimple && !typeof(System.Collections.IEnumerable).IsAssignableFrom(type);
    }

    private static Dictionary<string, object> ExtractProperties(object source)
    {
        Dictionary<string, object> properties = new();
        foreach (PropertyInfo property in source.GetType().GetProperties(BindingFlags.Public | BindingFlags.Instance))
        {
            if (property.PropertyType == typeof(CancellationToken)) { continue; }
            try { properties[property.Name] = property.GetValue(source); }
            catch { properties[property.Name] = null; }
        }
        return properties;
    }
}
'@
    $redisExpressionConditionExtractor.Replace('__PROJECT_NAME__', $ProjectName) | Set-Content "$backendRoot/Infrastructure/Redis/ExpressionConditionExtractor.cs"
}

# Azure Key Vault project (opcional)
$azureKeyVaultDependencyContainer = @"
namespace $ProjectName.KeyVault
{
    public static class DependencyContainer
    {
        public static IServiceCollection AddKeyVault(this IServiceCollection services)
        {
            services.AddSingleton<IKeyVaultSecretProvider, KeyVaultSecretProvider>();
            return services;
        }
    }
}
"@

$azureKeyVaultGlobalUsings = @"
global using System;
global using System.Collections.Concurrent;
global using System.Reflection;
global using System.Text.Json;
global using System.Threading;
global using System.Threading.Tasks;
global using Azure.Core;
global using Azure.Identity;
global using Azure.Security.KeyVault.Secrets;
global using $ProjectName.Abstractions.Shared;
global using Microsoft.Extensions.DependencyInjection;
global using Microsoft.Extensions.Options;
global using $ProjectName.KeyVault.Options;
global using $ProjectName.KeyVault.Providers;
"@

$azureKeyVaultOptions = @"
namespace $ProjectName.KeyVault.Options
{
    public class KeyVaultOptions
    {
        public const string SectionKey = nameof(KeyVaultOptions);
        public string ClientID { get; set; }
        public string KeyVaultName { get; set; }
        public string SecretName { get; set; }
    }
}
"@

$azureKeyVaultSecretProviderInterface = @"
namespace $ProjectName.KeyVault.Providers
{
    public interface IKeyVaultSecretProvider
    {
        Task<string> GetSecretAsync(CancellationToken cancellationToken = default);
        Task<string> GetSecretAsync(string keyVaultName, string secretName, CancellationToken cancellationToken = default);
        Task<T> GetSecretAsync<T>(string keyVaultName, string secretName, CancellationToken cancellationToken = default) where T : class;
    }
}
"@

$azureKeyVaultSecretProvider = @"
namespace $ProjectName.KeyVault.Providers
{
    public sealed class KeyVaultSecretProvider : IKeyVaultSecretProvider
    {
        private static readonly JsonSerializerOptions SerializerOptions = new() { PropertyNameCaseInsensitive = true };
        private readonly ConcurrentDictionary<string, SecretClient> Clients = new();
        private readonly TokenCredential Credential;
        private readonly KeyVaultOptions Options;

        public KeyVaultSecretProvider(IOptions<KeyVaultOptions> options)
        {
            ArgumentNullException.ThrowIfNull(options);
            ArgumentNullException.ThrowIfNull(options.Value);
            Options = options.Value;
            Credential = new DefaultAzureCredential(new DefaultAzureCredentialOptions { ManagedIdentityClientId = Options.ClientID });
        }

        public Task<string> GetSecretAsync(CancellationToken cancellationToken = default)
        {
            return GetSecretAsync(Options.KeyVaultName, Options.SecretName, cancellationToken);
        }

        public async Task<string> GetSecretAsync(string keyVaultName, string secretName, CancellationToken cancellationToken = default)
        {
            ArgumentException.ThrowIfNullOrWhiteSpace(keyVaultName);
            ArgumentException.ThrowIfNullOrWhiteSpace(secretName);
            SecretClient client = Clients.GetOrAdd(keyVaultName, name => new SecretClient(new Uri(`$"https://{name}.vault.azure.net/"), Credential));
            Azure.Response<KeyVaultSecret> response = await client.GetSecretAsync(secretName, cancellationToken: cancellationToken).ConfigureAwait(false);
            return response.Value.Value;
        }

        public async Task<T> GetSecretAsync<T>(string keyVaultName, string secretName, CancellationToken cancellationToken = default) where T : class
        {
            string json = await GetSecretAsync(keyVaultName, secretName, cancellationToken).ConfigureAwait(false);
            return JsonSerializer.Deserialize<T>(json, SerializerOptions);
        }
    }
}
"@

if ($USE_KEYVAULT) {
    New-Item -ItemType Directory -Path "$backendRoot/Infrastructure/KeyVault/Models" -Force | Out-Null
    New-Item -ItemType Directory -Path "$backendRoot/Infrastructure/KeyVault/Options" -Force | Out-Null
    New-Item -ItemType Directory -Path "$backendRoot/Infrastructure/KeyVault/Providers" -Force | Out-Null
    "" | Set-Content "$backendRoot/Infrastructure/KeyVault/Models/.gitkeep"
    $azureKeyVaultDependencyContainer | Set-Content "$backendRoot/Infrastructure/KeyVault/DependencyContainer.cs"
    $azureKeyVaultGlobalUsings | Set-Content "$backendRoot/Infrastructure/KeyVault/GlobalUsings.cs"
    $azureKeyVaultOptions | Set-Content "$backendRoot/Infrastructure/KeyVault/Options/KeyVaultOptions.cs"
    $azureKeyVaultSecretProviderInterface | Set-Content "$backendRoot/Infrastructure/KeyVault/Providers/IKeyVaultSecretProvider.cs"
    $azureKeyVaultSecretProvider | Set-Content "$backendRoot/Infrastructure/KeyVault/Providers/KeyVaultSecretProvider.cs"
}

# DependencyContainer class in IoC Project (Backend)
@"
namespace $ProjectName.IoC
{
    public static class DependencyContainer
    {
        public static IServiceCollection AddIoC(this IServiceCollection services, IConfiguration configuration)
        {
            services.Configure<EnvironmentOptions>(configuration.GetSection(EnvironmentOptions.SectionKey));
            $(if($USE_REDIS){"services.Configure<RedisOptions>(configuration.GetSection(RedisOptions.SectionKey));"})
            $(if($USE_KEYVAULT){"services.Configure<KeyVaultOptions>(configuration.GetSection(KeyVaultOptions.SectionKey));"})
            $(if($USE_REDIS){"services.AddRedisCache();"})

            services.AddCommands()
                    .AddQueries()
                    .AddValidators()$(if($USE_SQLSERVER){"`n                    .AddSqlServer(configuration)"})$(if($USE_MYSQL){"`n                    .AddMySql(configuration)"})$(if($USE_POSTGRES){"`n                    .AddPostgreSql(configuration)"})$(if($USE_ORACLE){"`n                    .AddOracle(configuration)"})$(if($USE_MONGO){"`n                    .AddMongoDb(configuration)"})$(if($USE_RABBITMQ){"`n                    .AddRabbitMq()"})$(if($USE_EXTERNAL_APIS){"`n                    .AddWebApis()"})$(if($USE_KEYVAULT){"`n                    .AddKeyVault()"});
            return services;
        }
    }
}
"@ | Set-Content "$backendRoot/Infrastructure/IoC/DependencyContainer.cs"

# GlobalUsings Validators
$validatorsGlobalUsings = @"
global using System.Reflection;
global using $ProjectName.Abstractions.Shared;
global using Microsoft.Extensions.DependencyInjection;
global using System;
"@
$validatorsGlobalUsings | Set-Content "$sharedRoot/Application/Validators/GlobalUsings.cs"

# GlobalUsings Infrastructure
$dbGlobalUsings = @"
global using System.Reflection;
global using $ProjectName.Abstractions.Shared;
global using Microsoft.Extensions.Configuration;
global using Microsoft.Extensions.DependencyInjection;
global using System;
global using __MODELS_NAMESPACE__;
"@

if ($USE_SQLSERVER) {
    $sqlServerGlobalUsings = @"
global using System.Reflection;
global using $ProjectName.Abstractions.Shared;
global using Microsoft.Extensions.Configuration;
global using Microsoft.Extensions.DependencyInjection;
global using Serilog;
global using Serilog.Sinks.MSSqlServer;
global using System;
global using System.Data;
global using $ProjectName.SqlServer.Models;
$(if($USE_KEYVAULT){"global using $ProjectName.KeyVault.Providers;"})
"@
    $sqlServerGlobalUsings | Set-Content "$backendRoot/Infrastructure/DataBases/SQLServer/GlobalUsings.cs"
}
if ($USE_MYSQL) {
    $dbGlobalUsings.Replace('__MODELS_NAMESPACE__', "$ProjectName.MySql.Models") | Set-Content "$backendRoot/Infrastructure/DataBases/MySQL/GlobalUsings.cs"
}
if ($USE_POSTGRES) {
    $dbGlobalUsings.Replace('__MODELS_NAMESPACE__', "$ProjectName.PostgreSql.Models") | Set-Content "$backendRoot/Infrastructure/DataBases/PostgreSQL/GlobalUsings.cs"
}
if ($USE_ORACLE) {
    $dbGlobalUsings.Replace('__MODELS_NAMESPACE__', "$ProjectName.Oracle.Models") | Set-Content "$backendRoot/Infrastructure/DataBases/Oracle/GlobalUsings.cs"
}

# GlobalUsings class in IoC Project
$iocGlobalUsings = @"
global using $ProjectName.Commands;
$(if($USE_SQLSERVER){"global using $ProjectName.SqlServer;"})
$(if($USE_MYSQL){"global using $ProjectName.MySql;"})
$(if($USE_POSTGRES){"global using $ProjectName.PostgreSql;"})
$(if($USE_ORACLE){"global using $ProjectName.Oracle;"})
$(if($USE_MONGO){"global using $ProjectName.MongoDb;"})
global using $ProjectName.Queries;
global using $ProjectName.Validators;
$(if($USE_RABBITMQ){"global using $ProjectName.RabbitMQ;"})
$(if($USE_EXTERNAL_APIS){"global using $ProjectName.WebApis;"})
$(if($USE_KEYVAULT){"global using $ProjectName.KeyVault;"})
$(if($USE_KEYVAULT){"global using $ProjectName.KeyVault.Options;"})
global using $ProjectName.IoC.Options;
global using Microsoft.Extensions.Configuration;
global using Microsoft.Extensions.DependencyInjection;
$(if($USE_REDIS){"global using $ProjectName.Redis;"})
$(if($USE_REDIS){"global using $ProjectName.Redis.Options;"})
"@
$iocGlobalUsings | Set-Content "$backendRoot/Infrastructure/IoC/GlobalUsings.cs"

# GlobalUsings Abstractions
@"
global using System;
global using System.Collections.Generic;
global using System.Linq;
global using System.Reflection;
global using Microsoft.Extensions.DependencyInjection;
"@ | Set-Content "$sharedRoot/Application/Abstractions/GlobalUsings.cs"

# GlobalUsings Controllers
$controllersGlobalUsings = @"
global using Microsoft.AspNetCore.Mvc;
global using Microsoft.AspNetCore.Http;
"@
$controllersGlobalUsings | Set-Content "$backendRoot/Api/Controllers/GlobalUsings.cs"

# GlobalUsings Entities (Shared)
$domainGlobalUsings = @"
"@
$domainGlobalUsings | Set-Content "$sharedRoot/Domain/GlobalUsings.cs"

# Options classes in IoC
New-Item -ItemType Directory -Path "$backendRoot/Infrastructure/IoC/Options" -Force | Out-Null

# EnvironmentOptions class in IoC
$environmentOptions = @"
namespace $ProjectName.IoC.Options
{
    public class EnvironmentOptions
    {
        public const string SectionKey = nameof(EnvironmentOptions);
        public string EnvironmentName { get; set; }
    }
}
"@
$environmentOptions | Set-Content "$backendRoot/Infrastructure/IoC/Options/EnvironmentOptions.cs"

# GlobalUsings Api
$apiGlobalUsings = @"
global using Microsoft.AspNetCore.Builder;
global using Microsoft.AspNetCore.Http;
global using Microsoft.Extensions.DependencyInjection;
global using Microsoft.Extensions.Logging;
global using System.Text.Json.Serialization;
global using $ProjectName.IoC;
global using Microsoft.OpenApi;
global using Microsoft.AspNetCore.Mvc;
global using $ProjectName.Api.WebApi.Configurations;
global using $ProjectName.Api.WebApi.Middleware;
global using $ProjectName.IoC.Options;
global using System;
"@
$apiGlobalUsings | Set-Content "$backendRoot/Api/WebApi/GlobalUsings.cs"

# GlobalUsings Tests
@"
global using FluentAssertions;
global using Xunit;
global using System;
"@ | Set-Content "tests/UnitTests/GlobalUsings.cs"

# API Configuration files
@"
namespace $ProjectName.Api.WebApi.Configurations
{
    public static class MiddlewaresConfiguration
    {
        public static WebApplication ConfigureWebApiMiddlewares(this WebApplication app)
        {
            app.UseSwagger();
            app.UseSwaggerUI(c =>
            {
                c.SwaggerEndpoint("v1/swagger.json", "API v1");
            });
            app.MapHealthChecks("/health");
            app.UseMiddleware<ErrorHandlerMiddleware>();
            app.UseRouting();
            app.MapControllers();
            return app;
        }
    }
}
"@ | Set-Content "$backendRoot/Api/WebApi/Configurations/MiddlewaresConfiguration.cs"
@"
namespace $ProjectName.Api.WebApi.Configurations
{
    public static class ServicesConfiguration
    {
        public static WebApplication ConfigureWebApiServices(this WebApplicationBuilder app)
        {
            app.Configuration.AddJsonFile(
                $"appsettings.{app.Configuration.GetSection(EnvironmentOptions.SectionKey)
                    .Get<EnvironmentOptions>()?.EnvironmentName ?? app.Environment.EnvironmentName}.json",
                optional: true,
                reloadOnChange: true);

            app.Services.AddControllers().AddJsonOptions(options =>
                options.JsonSerializerOptions.DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull);

            app.Services.AddEndpointsApiExplorer();
            app.Services.AddSwaggerGen(c =>
            {
                c.SwaggerDoc("v1", new OpenApiInfo
                {
                    Title = "API",
                    Version = "v1",
                    Description = "Clean Architecture API"
                });
            });
            app.Services.AddIoC(app.Configuration);
            app.Services.AddHttpClient();
            app.Services.AddAuthorization();
            app.Services.AddHealthChecks();
            return app.Build();
        }
    }
}
"@ | Set-Content "$backendRoot/Api/WebApi/Configurations/ServicesConfiguration.cs"

@"
namespace $ProjectName.Api.WebApi.Middleware
{
    public class ErrorHandlerMiddleware(RequestDelegate next, ILogger<ErrorHandlerMiddleware> logger)
    {
        public async Task Invoke(HttpContext context)
        {
            try
            {
                await next(context);
            }
            catch (Exception exception)
            {
                HttpResponse response = context.Response;
                if (response.HasStarted)
                {
                    logger.LogError(exception, "La respuesta ya comenz�. El error no se devuelve al cliente. {TraceId}", context.TraceIdentifier);
                    throw;
                }

                response.ContentType = "application/json";

                int statusCode = exception switch
                {
                    UnauthorizedAccessException => StatusCodes.Status401Unauthorized,
                    KeyNotFoundException => StatusCodes.Status404NotFound,
                    ArgumentException => StatusCodes.Status400BadRequest,
                    _ => StatusCodes.Status500InternalServerError
                };

                ProblemDetails problemDetails = new ProblemDetails
                {
                    Status = statusCode,
                    Title = statusCode == StatusCodes.Status500InternalServerError ? "Unexpected error" : "Request error",
                    Type = statusCode switch
                    {
                        StatusCodes.Status401Unauthorized => "https://httpstatuses.io/401",
                        StatusCodes.Status404NotFound => "https://httpstatuses.io/404",
                        StatusCodes.Status400BadRequest => "https://httpstatuses.io/400",
                        _ => "https://httpstatuses.io/500"
                    },
                    Detail = exception.Message,
                    Instance = $"{context.Request.Path} {context.Request.Method} "
                };
                logger.LogError(exception, "Error occurred with details {@ProblemDetails}", problemDetails);

                response.StatusCode = statusCode;
                await context.Response.WriteAsJsonAsync(problemDetails, CancellationToken.None);
            }
        }
    }
}
"@ | Set-Content "$backendRoot/Api/WebApi/Middleware/ErrorHandlerMiddleware.cs"

# Minimal API starter
@"
WebApplication.CreateBuilder(args)
    .ConfigureWebApiServices()
    .ConfigureWebApiMiddlewares()
    .Run();
"@ | Set-Content "$backendRoot/Api/WebApi/Program.cs"

# Dockerfile
@"
# Base image for $ProjectName (DB: $(if($USE_SQLSERVER){"SQL Server"} elseif($USE_MYSQL){"MySQL"} elseif($USE_POSTGRES){"PostgreSQL"} elseif($USE_ORACLE){"Oracle"} else{"Not selected"}))
FROM mcr.microsoft.com/dotnet/aspnet:10.0 AS base
WORKDIR /app
EXPOSE 8080

# Build stage
FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
ARG Configuration=Release
WORKDIR /src

# Copy project files
COPY $backendRoot/Api/WebApi/$ProjectName.WebApi.csproj $backendRoot/Api/WebApi/
COPY $sharedRoot/Application/Abstractions/$ProjectName.Abstractions.csproj $sharedRoot/Application/Abstractions/
COPY $backendRoot/Application/Commands/$ProjectName.Commands.csproj $backendRoot/Application/Commands/
COPY $backendRoot/Api/Controllers/$ProjectName.Controllers.csproj $backendRoot/Api/Controllers/
COPY $sharedRoot/Domain/$ProjectName.Domain.csproj $sharedRoot/Domain/
$(if($USE_SQLSERVER){"COPY $backendRoot/Infrastructure/DataBases/SQLServer/$ProjectName.SqlServer.csproj $backendRoot/Infrastructure/DataBases/SQLServer/"})
$(if($USE_MYSQL){"COPY $backendRoot/Infrastructure/DataBases/MySQL/$ProjectName.MySql.csproj $backendRoot/Infrastructure/DataBases/MySQL/"})
$(if($USE_POSTGRES){"COPY $backendRoot/Infrastructure/DataBases/PostgreSQL/$ProjectName.PostgreSql.csproj $backendRoot/Infrastructure/DataBases/PostgreSQL/"})
$(if($USE_ORACLE){"COPY $backendRoot/Infrastructure/DataBases/Oracle/$ProjectName.Oracle.csproj $backendRoot/Infrastructure/DataBases/Oracle/"})
$(if($USE_MONGO){"COPY $backendRoot/Infrastructure/DataBases/MongoDB/$ProjectName.MongoDb.csproj $backendRoot/Infrastructure/DataBases/MongoDB/"})
COPY $backendRoot/Infrastructure/IoC/$ProjectName.IoC.csproj $backendRoot/Infrastructure/IoC/
COPY $sharedRoot/Application/Models/$ProjectName.Models.csproj $sharedRoot/Application/Models/
COPY $backendRoot/Application/Queries/$ProjectName.Queries.csproj $backendRoot/Application/Queries/
COPY $sharedRoot/Application/Validators/$ProjectName.Validators.csproj $sharedRoot/Application/Validators/
$(if($USE_RABBITMQ){"COPY $backendRoot/Infrastructure/Messaging/RabbitMQ/$ProjectName.RabbitMQ.csproj $backendRoot/Infrastructure/Messaging/RabbitMQ/"})
$(if($USE_EXTERNAL_APIS){"COPY $backendRoot/Infrastructure/WebApis/$ProjectName.WebApis.csproj $backendRoot/Infrastructure/WebApis/"})
$(if($USE_REDIS){"COPY $backendRoot/Infrastructure/Redis/$ProjectName.Redis.csproj $backendRoot/Infrastructure/Redis/"})
$(if($USE_KEYVAULT){"COPY $backendRoot/Infrastructure/KeyVault/$ProjectName.KeyVault.csproj $backendRoot/Infrastructure/KeyVault/"})

# Restore dependencies
RUN dotnet restore $backendRoot/Api/WebApi/$ProjectName.WebApi.csproj

# Copy all source code
COPY . .

# Build project
WORKDIR /src/$backendRoot/Api/WebApi
RUN dotnet build $ProjectName.WebApi.csproj -c `${Configuration} -o /app/build

# Publish stage
FROM build AS publish
ARG Configuration=Release
RUN dotnet publish $ProjectName.WebApi.csproj -c `${Configuration} -o /app/publish /p:UseAppHost=false

# Final stage
FROM base AS final
WORKDIR /app
COPY --from=publish /app/publish .
ENTRYPOINT ["dotnet", "$ProjectName.WebApi.dll"]

# Helper commands:
# docker build -f $backendRoot/Api/WebApi/Dockerfile -t "$($ProjectName.ToLower())-api:latest" .
# docker container rm -f "$($ProjectName.ToLower())-api"
# docker run -d --name "$($ProjectName.ToLower())-api" -p $($DockerPort1):8080 "$($ProjectName.ToLower())-api:latest"

"@ | Set-Content "$backendRoot/Api/WebApi/Dockerfile"

# azure-pipelines.yml
@'
trigger:
    branches:
        include:
            - main

pool:
    vmImage: ubuntu-latest

steps:
- checkout: none

- task: SSH@0
    displayName: Deploy API __PROJECT_NAME__
    inputs:
        sshEndpoint: UbuntuServer
        runOptions: inline
        inline: |
            cd /var/www/__PROJECT_DIR__/__PROJECT_NAME__
            chmod +x $backendRoot/Api/WebApi/deploy.sh
            ./$backendRoot/Api/WebApi/deploy.sh
        failOnStdErr: false
'@ | Set-Content "$backendRoot/Api/WebApi/azure-pipelines.yml"

$projectDirName = "api-$($ProjectName.ToLower())"
$projectSlug = $ProjectName.ToLower().Replace('.', '-').Replace('_', '-')
$azurePipelinesContent = Get-Content -Raw "$backendRoot/Api/WebApi/azure-pipelines.yml"
$azurePipelinesContent = $azurePipelinesContent.Replace("__PROJECT_DIR__", $projectDirName).Replace("__PROJECT_NAME__", $ProjectName)
$azurePipelinesContent | Set-Content "$backendRoot/Api/WebApi/azure-pipelines.yml"

# deploy.sh
$deployScript = @'
#!/bin/bash
set -e

BASE_DIR="/var/www/__PROJECT_DIR__"
APP_DIR="$BASE_DIR/__PROJECT_NAME__"
IMAGE_NAME="webapi-__PROJECT_SLUG__"
BRANCH="main"
TZ="America/Mexico_City"
REPO_URL="https://davidvazquezpalestino.visualstudio.com/__PROJECT_NAME__/_git/__PROJECT_NAME__"

echo "====================================="
echo "Deploy API __PROJECT_NAME__ (simple)"
echo "Rama: $BRANCH"
echo "Timezone: $TZ"
echo "====================================="

# 1. Obtener codigo
if [ ! -d "$APP_DIR/.git" ]; then
    echo "Clonando repositorio..."
    cd "$BASE_DIR"
    git clone -b $BRANCH $REPO_URL
else
    echo "Actualizando repositorio..."
    cd "$APP_DIR"
    git fetch origin
    git checkout $BRANCH
    git reset --hard origin/$BRANCH
fi

# 2. Build de imagen
echo "Construyendo imagen Docker..."
docker build -t $IMAGE_NAME .

# 3. Detener y eliminar contenedores existentes
echo "Eliminando contenedores previos..."
docker rm -f webapi-__PROJECT_SLUG__1 webapi-__PROJECT_SLUG__2 webapi-__PROJECT_SLUG__3 webapi-__PROJECT_SLUG__4 || true

# 4. Levantar nuevas instancias
echo "Levantando contenedores..."
docker run -d -e TZ=$TZ -p __DOCKER_PORT_1__:8080 --name webapi-__PROJECT_SLUG__1 $IMAGE_NAME
docker run -d -e TZ=$TZ -p __DOCKER_PORT_2__:8080 --name webapi-__PROJECT_SLUG__2 $IMAGE_NAME
docker run -d -e TZ=$TZ -p __DOCKER_PORT_3__:8080 --name webapi-__PROJECT_SLUG__3 $IMAGE_NAME
docker run -d -e TZ=$TZ -p __DOCKER_PORT_4__:8080 --name webapi-__PROJECT_SLUG__4 $IMAGE_NAME

echo "====================================="
echo "Deploy finalizado correctamente"
echo "====================================="
'@

$deployDir = Split-Path "$backendRoot/Api/WebApi/deploy.sh" -Parent
if (-not (Test-Path $deployDir)) {
    New-Item -ItemType Directory -Path $deployDir -Force | Out-Null
}
$deployScript | Set-Content "$backendRoot/Api/WebApi/deploy.sh"

if (Test-Path "$backendRoot/Api/WebApi/deploy.sh") {
    $deployScriptContent = Get-Content -Raw "$backendRoot/Api/WebApi/deploy.sh"
    if ($deployScriptContent) {
        $deployScriptContent = $deployScriptContent.Replace("__PROJECT_DIR__", $projectDirName).Replace("__PROJECT_NAME__", $ProjectName).Replace("__PROJECT_SLUG__", $projectSlug).Replace("__DOCKER_PORT_1__", "$DockerPort1").Replace("__DOCKER_PORT_2__", "$DockerPort2").Replace("__DOCKER_PORT_3__", "$DockerPort3").Replace("__DOCKER_PORT_4__", "$DockerPort4")
        $deployScriptContent | Set-Content "$backendRoot/Api/WebApi/deploy.sh"
    }
}


# =========================
# CLEAN ARCHITECTURE DOC
# =========================
Write-Host "Writing documentation/architecture-guide.md..." -ForegroundColor Yellow
New-Item -ItemType Directory -Path "documentation" -Force | Out-Null
$architectureGuide = @'

# Guía de arquitectura — ASP.NET Core Web API + Blazor

Esta plantilla sigue **Clean Architecture** (Robert C. Martin,
"Uncle Bob") con separación de Backend, Frontend y código Compartido.

- **Clean Architecture** organiza el código en capas concéntricas para que
  el dominio y la lógica de aplicación no dependan de frameworks, UI,
  base de datos o agentes externos.

## Estructura del proyecto

```
{ProjectName}
/src
  /Backend                      # API ASP.NET Core (adaptadores + infraestructura)
    /Api
      /WebApi                   # Host ASP.NET Core (Framework & Drivers)
      /Controllers              # Adaptadores de entrada (Controladores HTTP)
    /Application
      /Commands                 # Casos de uso de escritura
      /Queries                  # Casos de uso de lectura
    /Shared                     # Código compartido entre Backend y Frontend
      /Domain                   # Entidades, ValueObjects, Enums, Interfaces (puertos)
      /Application
        /Abstractions             # Puertos de entrada y salida
        /Models                   # DTOs compartidos
        /Validators               # Validadores compartidos
    /Infrastructure             # Detalles técnicos
      /IoC                      # Composición raíz
      /DataBases                # Persistencia (EF Core, repositorios)
      /Messaging/RabbitMQ       # Mensajería (opcional)
      /Redis                    # Caché distribuida (opcional)
      /KeyVault                 # Secretos (opcional)
      /WebApis                  # Gateways a APIs externas (opcional)
  /Frontend                     # Frontend Blazor WebAssembly (opcional)
    /Blazor                     # Proyecto Blazor WebAssembly
      /Application
        /Viewmodels
      /Infrastructure
        /WebApis
      /Presentation
        /Views
          /Clients
            /Web
              /Mobile
/tests
  /UnitTests
/documentation
  architecture-guide.md
```

## Capas

### Shared (código compartido)
Contiene lo que se reutiliza entre Backend y Frontend:
- **Domain**: Entidades, ValueObjects, Enums e interfaces de puertos del dominio.
- **Application/Abstractions**: Puertos de aplicación (contratos de casos de uso).
- **Application/Models**: DTOs compartidos.
- **Application/Validators**: Reglas de validación compartidas.

### Backend
- **Api/Controllers**: Adaptadores de entrada que exponen endpoints HTTP.
- **Api/WebApi**: Host ASP.NET Core, middlewares, configuraciones, Program.cs.
- **Application/Commands**: Casos de uso que mutan estado.
- **Application/Queries**: Casos de uso que solo leen estado.
- **Infrastructure/IoC**: Composición raíz donde se registran implementaciones concretas.
- **Infrastructure/DataBases**: EF Core, Dapper, repositorios, migraciones.
- **Infrastructure/Redis, KeyVault, Messaging, WebApis**: Adaptadores de salida.

## Regla de la dependencia

Las dependencias apuntan hacia adentro:

```
Frontend ──► Shared
Backend    ──► Shared
Backend    ──► Backend (capas internas)
```

- `Shared` no referencia nada (es el núcleo compartido).
- `Backend` referencia `Shared` y sus propias capas internas.
- `Frontend` referencia `Shared`.

---

## 🔑 Cómo encaja en Hexagonal

- **Shared/Domain** → el núcleo: entidades y contratos (puertos).
- **Shared/Application** → casos de uso, DTOs, validadores.
- **Backend/Api** → adaptadores de interfaz (controllers, gateways).
- **Backend/Infrastructure** → detalles técnicos (persistencia, mensajería, Redis, KeyVault, IoC).
- **Backend/Api/WebApi** → host web (ASP.NET Core Web API).
- **Frontend/Blazor** → UI cliente que consume la API.
- **Tests** → organizados por feature, validando use cases y reglas.

---

## 5. Estructura de carpetas de esta plantilla

Referencias entre proyectos:

| Proyecto        | Referencia a                       |
|-----------------|------------------------------------|
| Shared/Domain   | *(ninguna)*                        |
| Shared/Models   | Shared/Domain                      |
| Shared/Abstractions | Shared/Domain, Shared/Models    |
| Shared/Validators | Shared/Domain, Shared/Models     |
| Backend/Commands | Shared/Domain, Shared/Abstractions, Shared/Models |
| Backend/Queries | Shared/Domain, Shared/Abstractions, Shared/Models |
| Backend/Controllers | Shared/Domain, Shared/Abstractions, Shared/Models, Backend/Commands, Backend/Queries |
| Backend/IoC     | Shared, Backend/Application, Backend/Api/Controllers, Backend/Infrastructure |
| Backend/DataBases | Shared/Domain                    |
| Backend/Api/WebApi | Backend/Infrastructure/IoC      |
| Frontend/Blazor | Shared/Domain, Shared/Models, Shared/Abstractions |
| UnitTests       | Shared, Backend/Application       |

---

## 9. Beneficios de Clean Architecture

- **Cambios localizados:** cada caso de uso vive en su capa; modificarlo no afecta a otras capas.
- **Testabilidad:** Entities y UseCases se prueban sin frameworks.
- **Sustituibilidad:** cambiar EF Core por Dapper, SQL Server por Postgres, o REST por gRPC es un cambio en una capa externa.
- **Escalabilidad cognitiva:** un desarrollador solo necesita entender la capa que está tocando.
- **Código compartido:** dominios, modelos y validadores viven en `Shared/` y son reutilizados por Backend y Frontend.

---

## 10. Lecturas recomendadas

- Robert C. Martin — *Clean Architecture* (2017).
- Alistair Cockburn — *Hexagonal Architecture* (Ports & Adapters).
- Jeffrey Palermo — *Onion Architecture*.
- Vaughn Vernon — *Implementing Domain-Driven Design'.
- Microsoft — *ASP.NET Core documentation*.
'@
$architectureGuide | Set-Content "documentation/architecture-guide.md"

# Register documentation folder as a Solution Folder in the .slnx file
$slnxFile = "$ProjectName.slnx"
if (Test-Path $slnxFile) {
    [xml]$slnx = Get-Content $slnxFile -Raw
    $root = $slnx.DocumentElement
    $folder = @($root.Folder) | Where-Object { $_ -and $_.Name -eq '/documentation/' } | Select-Object -First 1
    if (-not $folder) {
        $folder = $slnx.CreateElement('Folder')
        $folder.SetAttribute('Name', '/documentation/')
        [void]$root.AppendChild($folder)
    }
    foreach ($docPath in @('documentation/README.md', 'documentation/architecture-guide.md', 'documentation/CONTRIBUTING.md')) {
        $hasFile = @($folder.File) | Where-Object { $_ -and $_.Path -eq $docPath } | Select-Object -First 1
        if (-not $hasFile) {
            $file = $slnx.CreateElement('File')
            $file.SetAttribute('Path', $docPath)
            [void]$folder.AppendChild($file)
        }
    }
    $slnx.Save((Resolve-Path $slnxFile))
}

# Git ignore
dotnet new gitignore

# .gitattributes
Write-Host "Writing .gitattributes..." -ForegroundColor Yellow
@'
* text=auto
*.cs text eol=crlf
*.razor text eol=crlf
*.cshtml text eol=crlf
*.css text eol=crlf
*.scss text eol=crlf
*.js text eol=crlf
*.ts text eol=crlf
*.json text eol=crlf
*.xml text eol=crlf
*.yml text eol=lf
*.yaml text eol=lf
*.sh text eol=lf
*.dockerfile text eol=lf
Dockerfile text eol=lf
'@ | Set-Content ".gitattributes"

# .editorconfig
Write-Host "Writing .editorconfig..." -ForegroundColor Yellow
@'
root = true

[*]
charset = utf-8
end_of_line = crlf
insert_final_newline = true
trim_trailing_whitespace = true

[*.cs]
indent_style = space
indent_size = 4

[*.razor]
indent_style = space
indent_size = 4

[*.{json,yml,yaml}]
indent_style = space
indent_size = 2

[*.md]
trim_trailing_whitespace = false

[*.{sh,bash}]
end_of_line = lf
'@ | Set-Content ".editorconfig"

# README.md
Write-Host "Writing documentation/README.md..." -ForegroundColor Yellow
$readme = @'
# $ProjectName

ASP.NET Core Web API con Clean Architecture + Blazor (opcional).

## Arquitectura

Este proyecto combina:
- **Clean Architecture**: Capas concéntricas donde el dominio es el centro
- **Separación Backend/Frontend/Shared**: Backend en `src/Backend`, Frontend en `src/Frontend`, código compartido en `src/Backend/Shared`

Para más detalles, consulta [architecture-guide.md](architecture-guide.md).

## Estructura del Proyecto

```text
src/
├── Backend/                    # API ASP.NET Core
│   ├── Api/
│   │   ├── Controllers         # Controladores HTTP
│   │   └── WebApi              # Host ASP.NET Core
│   ├── Application/
│   │   ├── Commands            # Casos de uso de escritura
│   │   └── Queries             # Casos de uso de lectura
│   ├── Shared/                 # Código compartido (Dominio, Modelos, Validadores, Abstractions)
│   │   ├── Domain/
│   │   └── Application/
│   │       ├── Abstractions/
│   │       ├── Models/
│   │       └── Validators/
│   └── Infrastructure/         # IoC, DataBases, Messaging, Redis, KeyVault
└── Frontend/                   # Frontend Blazor (opcional)
    └── Blazor/
        ├── Application/
        │   └── Viewmodels/
        ├── Infrastructure/
        │   └── WebApis/
        └── Presentation/
            └── Views/
                └── Clients/
                    └── Web/
                        └── Mobile/
```

## Configuración

Edita los archivos `appsettings.json` para configurar:
- Connection strings de base de datos
- Configuración de JWT
- Configuración de Redis
- Configuración de RabbitMQ (si aplica)

## Ejecutar

```bash
# Backend
dotnet run --project src/Backend/Api/WebApi

# Frontend (si se seleccionó Blazor)
dotnet run --project src/Frontend/Blazor
```

## Tests

```bash
dotnet test
```

## Contribuir

Para conocer el flujo de trabajo con Git, convenciones de commits y el checklist antes de hacer push, consulta [CONTRIBUTING.md](CONTRIBUTING.md).

---
Powered by David Vazquez Palestino
'@
$readmeContent = $readme -replace '\$ProjectName', $ProjectName
$readmeContent | Set-Content "documentation/README.md"

# CONTRIBUTING.md
Write-Host "Writing documentation/CONTRIBUTING.md..." -ForegroundColor Yellow
$contributing = @'
# Guía de contribución — $ProjectName

Este documento describe el flujo de trabajo con Git, las convenciones de commits y el checklist que seguimos antes de subir cambios.

## Configuración inicial de Git

```bash
# Configurar identidad
git config --global user.name "Tu Nombre"
git config --global user.email "tu@email.com"

# Ver configuración
git config --list
```

## Flujo de ramas (GitHub Flow)

Usamos un modelo simple basado en ramas de corta duración:

1. `main` siempre debe estar en estado desplegable.
2. Cada cambio nace en una rama `feature/`, `fix/` o `docs/`.
3. Se abre un Pull Request antes de fusionar.

```bash
# Actualizar la rama principal
git checkout main
git pull origin main

# Crear una rama de trabajo
git checkout -b feature/nombre-descriptivo

# Hacer cambios y commits
git add .
git commit -m "feat: descripción clara del cambio"

# Subir la rama
git push -u origin feature/nombre-descriptivo
```

## Convención de commits

Seguimos [Conventional Commits](https://www.conventionalcommits.org/) para mantener un historial legible y facilitar la generación de changelogs.

| Tipo      | Uso                                                   |
|-----------|-------------------------------------------------------|
| `feat`    | Nueva funcionalidad                                   |
| `fix`     | Corrección de un bug                                  |
| `docs`    | Cambios en documentación                              |
| `style`   | Formato, espacios, punto y coma                       |
| `refactor`| Reestructuración de código sin cambiar comportamiento |
| `test`    | Agregar o corregir tests                              |
| `chore`   | Tareas de mantenimiento, dependencias, etc.           |

Ejemplos:

```bash
git commit -m "feat(auth): agregar login con JWT"
git commit -m "fix(api): corregir manejo de timeouts"
git commit -m "docs(readme): actualizar instrucciones de ejecución"
```

## Comandos útiles

```bash
# Ver estado
git status

# Ver cambios antes de commitear
git diff

# Ver historial
git log --oneline --graph --decorate

# Descartar cambios locales no deseados
git checkout -- nombre-del-archivo

# Actualizar la rama actual con lo último de main
git pull origin main

# Resolver conflictos durante un merge
git status
# editar archivos en conflicto
git add .
git commit -m "merge: resolver conflictos con main"
```

## Checklist antes de hacer push

- [ ] El proyecto compila (`dotnet build`).
- [ ] Los tests pasan (`dotnet test`).
- [ ] No hay warnings que introduzcan deuda técnica.
- [ ] El mensaje de commit sigue la convención.
- [ ] La rama está actualizada con `main`.
- [ ] Se actualizó la documentación si el cambio lo requiere.
- [ ] Se revisó el diff antes de subir.

## Estilo de código

El repositorio incluye un archivo `.editorconfig`. Asegúrate de que tu editor lo respete para mantener la consistencia en:

- Indentación con 4 espacios en C# y Razor.
- Indentación con 2 espacios en JSON, YAML y similares.
- UTF-8 como codificación.
- Líneas finales normalizadas según el tipo de archivo.

---
Powered by David Vazquez Palestino
'@
$contributingContent = $contributing -replace '\$ProjectName', $ProjectName
$contributingContent | Set-Content "documentation/CONTRIBUTING.md"

$endTime = Get-Date
$duration = $endTime - $startTime
$hours = [int]$duration.TotalHours
$minutes = $duration.Minutes
$seconds = $duration.Seconds

Write-Host "Clean Architecture solution created successfully!"
Write-Host "Powered by David Vazquez Palestino" -ForegroundColor DarkGray
Write-Host "Time elapsed: $($hours)h $($minutes)m $($seconds)s" -ForegroundColor Green