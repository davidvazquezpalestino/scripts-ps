# Guía de Arquitectura — Hexagonal Architecture (Puertos y Adaptadores)

Los scripts de este repositorio (`dotnet-new-api.ps1`, `dotnet-new-blazor-tailwind.ps1`, `dotnet-new-console.ps1`, `dotnet-new-blazor-boostrap.ps1`) scafflean proyectos .NET siguiendo **Hexagonal Architecture** (Ports & Adapters).

Hexagonal Architecture y Clean Architecture son estilos relacionados pero distintos. Clean Architecture organiza el código en capas concéntricas con la regla de dependencia hacia adentro; Hexagonal Architecture aísla el dominio definiendo explícitamente **puertos** (interfaces que el dominio expone) y **adaptadores** (implementaciones concretas de esos puertos: bases de datos, APIs externas, mensajería, UI, consola). Los scaffolds de este repositorio aplican el modelo hexagonal: el dominio no conoce nada del exterior, y toda comunicación con el exterior pasa por un puerto implementado por un adaptador.

## 1. Idea central

El dominio (reglas de negocio) vive en el centro y **no conoce nada del exterior**. Todo lo que rodea al dominio son **puertos** (interfaces que definen qué necesita el dominio) y **adaptadores** (implementaciones concretas de esos puertos: bases de datos, APIs externas, mensajería, UI, consola, etc.).

Las dependencias apuntan **hacia adentro**:

```
Exterior (Frameworks & Drivers) → Adaptadores → Puertos → Dominio (reglas de negocio)
```

Nunca al revés: el dominio nunca referencia Infrastructure ni Api.

## 2. Capas y qué contienen

| Capa | Ubicación en el scaffold | Responsabilidad | Depende de |
|------|--------------------------|-----------------|------------|
| **Domain** | `src/Domain` | Entidades, ValueObjects, Enums, Interfaces (puertos), Shared/Errors | Nada (capa central) |
| **Application** | `src/Application/…` | Casos de uso, comandos, consultas, validadores, modelos de aplicación | Domain |
| **Infrastructure** | `src/Infrastructure/…` | Implementaciones de puertos: DataBases, Messaging, WebApis, Redis, KeyVault, ViewModels | Domain + Application (abstracciones) |
| **Api / Web / Client / Console** | `src/Api`, `src/Web`, `src/Client` | Puntos de entrada: controladores, Razor views, Blazor client, consola | Infrastructure + Application + Domain |

## 3. Regla de la dependencia

> Las capas internas no pueden depender de capas externas. Las dependencias solo fluyen hacia adentro.

Esto permite:
- Cambiar la base de datos (SQL Server ↔ PostgreSQL ↔ MongoDB) sin tocar el dominio.
- Cambiar la UI (Blazor, API, consola) sin tocar la lógica de negocio.
- Probar el dominio y los casos de uso aislados, sin adaptadores reales.

## 4. Mapeo con el scaffold de los scripts

### dotnet-new-api.ps1

```
src/
├── Domain/                          # Entidades, ValueObjects, Interfaces (puertos)
├── Application/
│   ├── Abstractions/                # Interfaces de casos de uso (puertos de aplicación)
│   ├── Commands / Queries           # Casos de uso
│   ├── Models / Validators          # Modelos y reglas de validación de aplicación
├── Infrastructure/
│   ├── DataBases/{SQLServer,MySQL,PostgreSQL,Oracle,MongoDB}  # Adaptadores de persistencia
│   ├── Messaging/RabbitMQ           # Adaptador de mensajería
│   ├── WebApis                      # Adaptador de APIs externas
│   ├── Redis / KeyVault             # Adaptadores de caché y secretos
│   └── IoC                          # Composición raíz (Frameworks & Drivers)
├── Api/
│   ├── Controllers                  # Adaptador de entrada (entry point HTTP)
│   └── WebApi                       # Host de la API
└── tests/
    └── UnitTests
```

Los adaptadores de infraestructura implementan las interfaces definidas en `Application/Abstractions` (puertos). `IoC` ensambla todo y `Api/WebApi` expone la API.

### dotnet-new-blazor-tailwind.ps1 / dotnet-new-blazor-boostrap.ps1

```
src/
├── Domain/                          # Entidades, Interfaces (IAuthGateway, IJwtTokenGateway), ValueObjects, Errores
├── Application/
│   ├── Abstractions/                # Casos de uso y registros de servicios
│   └── Validators                   # Validación de aplicación
├── Infrastructure/
│   ├── ViewModels                   # Adaptadores de presentación (ViewModels)
│   └── WebApi                       # Adaptador de llamada a API (AuthGateway, JwtTokenGateway, Handlers)
├── Web/
│   ├── IoC                          # Composición raíz del cliente
│   └── Views                        # Razor Class Library (UI)
└── Web/Client                       # Blazor WASM (punto de entrada)
```

El dominio define `IAuthGateway` y `IJwtTokenGateway`; `Infrastructure/WebApi` las implementa (`AuthGateway`, `JwtTokenGateway`); `Web/IoC` las inyecta en el cliente.

### dotnet-new-console.ps1

```
src/
├── Domain/                          # Reglas de negocio (puertos)
├── Application/                     # Casos de uso (UseCases)
├── Infrastructure/                  # Adaptadores (gateways, presenters)
├── Api/IoC                          # Composición raíz
└── Api/Console                      # UI de consola
```

## 5. Puertos vs Adaptadores (con ejemplos reales del scaffold)

**Puerto** = interfaz que el dominio expone para hablar con el exterior. Ejemplos generados:
- `src/Domain/Interfaces/Auth/IAuthGateway.cs` — `LoginAsync`, `LogoutAsync`
- `src/Domain/Interfaces/Auth/IJwtTokenGateway.cs` — `GetTokenAsync`, `SetTokenAsync`, …
- `src/Application/Abstractions/Caching/ICacheGateway.cs` — `GetOrSetAsync`, `InvalidateAsync`

**Adaptador** = implementación concreta de un puerto. Ejemplos generados:
- `src/Infrastructure/WebApi/Auth/AuthGateway.cs` — implementa `IAuthGateway` llamando a una API HTTP.
- `src/Infrastructure/WebApi/Auth/JwtTokenGateway.cs` — implementa `IJwtTokenGateway` usando `localStorage` (Blazor).
- `src/Infrastructure/DataBases/SQLServer/…` — adaptador de persistencia SQL Server.

**Entry point / driver** = quien dispara un caso de uso desde fuera:
- `src/Api/Controllers` (API)
- `src/Web/Views/Pages` + `src/Web/Client` (Blazor)
- `src/Api/Console/Program.cs` (Consola)

## 6. Convenciones del scaffold

- Cada capa vive en su propio proyecto (`.csproj`) dentro de una subcarpeta, para aislar `bin/`/`obj`.
- Las clases `Class1.cs` generadas por las plantillas de `dotnet new` se eliminan.
- Se quita `<Nullable>enable</Nullable>` de todos los `.csproj`.
- Cada proyecto de infraestructura trae su propia `DependencyContainer` con métodos de extensión (`AddSqlServer`, `AddViewModels`, `AddWebApi`, etc.).
- `RegisterServices` en `Application/Abstractions/Shared` permite auto-registro por ensamblado.
- Los tests (xUnit v3) referencian `Domain` y `Application/Abstractions`, nunca `Infrastructure`.

## 7. Por qué este modelo

1. **Independencia de frameworks**: el dominio no sabe de Entity Framework, ASP.NET Core, Blazor ni RabbitMQ.
2. **Probabilidad de prueba**: se testean casos de uso sin levantar bases de datos ni APIs.
3. **Intercambiabilidad**: se puede cambiar SQL Server por PostgreSQL, o Blazor por una API, sin tocar reglas de negocio.
4. **Mantenibilidad**: cada cambio de requisito de negocio toca solo `Domain` o `Application`; cada cambio técnico toca solo `Infrastructure` o `Api/Web/Client`.

## 8. Flujo típico de una petición

```
Cliente (HTTP / Blazor / Consola)
        ↓
Controller / ViewModel / Program.cs   (Entry point, Frameworks & Drivers)
        ↓
Caso de uso (Command / Query)         (Application)
        ↓
Puerto (interfaz en Domain/Abstractions)
        ↓
Adaptador (SQL Server, Redis, WebApi…) (Infrastructure)
        ↓
Base de datos / API externa / Cola     (Exterior)
```

La respuesta regresa por el mismo camino inverso, sin que el dominio nunca dependa de un adaptador concreto.

---
*Powered by David Vázquez Palestino — Hexagonal Architecture (Ports & Adapters) scaffolding.*
