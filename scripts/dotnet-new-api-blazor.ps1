param(
    [Parameter(Mandatory = $false)]
    [string]$ProjectName,
    [Parameter(Mandatory = $false)]
    [string]$OutputPath = "."
)

$ErrorActionPreference = "Stop"

function ConvertTo-BackendLayerPath {
    param(
        [string]$RelativePath,
        [array]$Mappings
    )

    $normalizedPath = $RelativePath.Replace('/', '\').TrimStart('\')
    foreach ($mapping in $Mappings) {
        $sourcePrefix = $mapping.Source.TrimEnd('\')
        if ($normalizedPath.Equals($sourcePrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
            return $mapping.Destination
        }
        if ($normalizedPath.StartsWith($sourcePrefix + '\', [System.StringComparison]::OrdinalIgnoreCase)) {
            $suffix = $normalizedPath.Substring($sourcePrefix.Length).TrimStart('\')
            return Join-Path $mapping.Destination $suffix
        }
    }

    throw "No se pudo asignar una ruta a una capa del Backend: $RelativePath"
}

if ([string]::IsNullOrWhiteSpace($ProjectName)) {
    $ProjectName = Read-Host "Nombre del proyecto"
}
$baseProjectName = $ProjectName

$apiGenerator = Join-Path $PSScriptRoot "dotnet-new-api.ps1"
$blazorGenerator = Join-Path $PSScriptRoot "dotnet-new-blazor-boostrap.ps1"
foreach ($generator in @($apiGenerator, $blazorGenerator)) {
    if (-not (Test-Path -LiteralPath $generator -PathType Leaf)) {
        throw "No se encontró el generador requerido: $generator"
    }
}

if (-not (Test-Path -LiteralPath $OutputPath)) {
    New-Item -ItemType Directory -Path $OutputPath -Force | Out-Null
}
$outputDirectory = (Resolve-Path -LiteralPath $OutputPath).Path
$projectRoot = Join-Path $outputDirectory $baseProjectName
if (Test-Path -LiteralPath $projectRoot) {
    throw "La carpeta de destino ya existe: $projectRoot"
}

$stageRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("dotnet-new-api-blazor-" + [guid]::NewGuid().ToString("N"))
$backendWorkspace = Join-Path $stageRoot "Backend"
$frontendWorkspace = Join-Path $stageRoot "Frontend"
New-Item -ItemType Directory -Path $backendWorkspace, $frontendWorkspace -Force | Out-Null

try {
    Write-Host "Generando Backend (API)..." -ForegroundColor Cyan
    Push-Location $backendWorkspace
    try {
        . $apiGenerator -ProjectName $baseProjectName
    }
    finally {
        Pop-Location
    }

    Write-Host "Generando Frontend (Blazor Bootstrap)..." -ForegroundColor Cyan
    $blazorCombinedGenerator = Join-Path $stageRoot "dotnet-new-blazor-combined.ps1"
    $blazorScriptContent = Get-Content -LiteralPath $blazorGenerator -Raw
    $projectNamePrompt = '$ProjectName = Read-Host "Nombre del proyecto"'
    if ([regex]::Matches($blazorScriptContent, [regex]::Escape($projectNamePrompt)).Count -ne 1) {
        throw "No se encontró exactamente una solicitud de nombre en el generador Blazor."
    }
    $frontendProjectNameAssignment = '$ProjectName = "' + $baseProjectName + '.Frontend"'
    $blazorScriptContent = $blazorScriptContent.Replace($projectNamePrompt, $frontendProjectNameAssignment)
    Set-Content -LiteralPath $blazorCombinedGenerator -Value $blazorScriptContent

    Push-Location $frontendWorkspace
    try {
        . $blazorCombinedGenerator
    }
    finally {
        Pop-Location
    }

    $backendProjectRoot = Join-Path $backendWorkspace $baseProjectName
    if (-not (Test-Path -LiteralPath (Join-Path $backendProjectRoot "src"))) {
        throw "El generador no creó la carpeta src esperada: $backendProjectRoot"
    }

    $frontendRoots = @(Get-ChildItem -LiteralPath $frontendWorkspace -Directory | Where-Object {
        Test-Path -LiteralPath (Join-Path $_.FullName "src")
    })
    if ($frontendRoots.Count -ne 1) {
        throw "Se esperaba un proyecto Frontend generado, se encontraron $($frontendRoots.Count)."
    }
    $frontendProjectRoot = $frontendRoots[0].FullName
    $frontendScaffoldName = Split-Path $frontendProjectRoot -Leaf
    $frontendProjectName = "$baseProjectName.Frontend"
    if ($frontendScaffoldName -ne $frontendProjectName) {
        $textExtensions = @(".cs", ".csproj", ".razor", ".json", ".yml", ".yaml", ".md", ".sh", ".config", ".xml")
        Get-ChildItem -LiteralPath $frontendProjectRoot -Recurse -File | Where-Object {
            $relativePath = $_.FullName.Substring($frontendProjectRoot.Length).TrimStart('\')
            ($_.Extension -in $textExtensions -or $_.Name -eq "Dockerfile") -and
            $relativePath -notmatch '(^|\\)(bin|obj)\\'
        } | ForEach-Object {
            $content = Get-Content -LiteralPath $_.FullName -Raw
            $content = $content.Replace("$frontendScaffoldName.", "$frontendProjectName.")
            Set-Content -LiteralPath $_.FullName -Value $content
        }

        Get-ChildItem -LiteralPath $frontendProjectRoot -Recurse -Filter *.csproj | ForEach-Object {
            if ($_.BaseName.StartsWith("$frontendScaffoldName.", [System.StringComparison]::OrdinalIgnoreCase)) {
                $newProjectPath = Join-Path $_.DirectoryName ($_.Name.Replace("$frontendScaffoldName.", "$frontendProjectName."))
                Move-Item -LiteralPath $_.FullName -Destination $newProjectPath
            }
        }
        Rename-Item -LiteralPath $frontendProjectRoot -NewName $frontendProjectName
        $frontendProjectRoot = Join-Path $frontendWorkspace $frontendProjectName
    }

    New-Item -ItemType Directory -Path (Join-Path $projectRoot "src\Backend"), (Join-Path $projectRoot "src\Frontend"), (Join-Path $projectRoot "tests\Backend"), (Join-Path $projectRoot "tests\Frontend"), (Join-Path $projectRoot "documentation\Backend"), (Join-Path $projectRoot "documentation\Frontend") -Force | Out-Null
    Copy-Item -Path (Join-Path $backendProjectRoot "src\*") -Destination (Join-Path $projectRoot "src\Backend") -Recurse -Force
    Copy-Item -Path (Join-Path $frontendProjectRoot "src\*") -Destination (Join-Path $projectRoot "src\Frontend") -Recurse -Force
    Copy-Item -Path (Join-Path $backendProjectRoot "tests\*") -Destination (Join-Path $projectRoot "tests\Backend") -Recurse -Force
    Copy-Item -Path (Join-Path $frontendProjectRoot "tests\*") -Destination (Join-Path $projectRoot "tests\Frontend") -Recurse -Force

    $backendSourcePathMappings = @(
        @{ Source = "Adapters\Controllers"; Destination = "Presentation\Controllers" },
        @{ Source = "Adapters\WebApis"; Destination = "Infrastructure\WebApis" },
        @{ Source = "Frameworks\WebApi"; Destination = "Presentation\WebApi" },
        @{ Source = "Frameworks\IoC"; Destination = "Infrastructure\IoC" },
        @{ Source = "Frameworks\DataBases"; Destination = "Infrastructure\DataBases" },
        @{ Source = "Frameworks\Messaging"; Destination = "Infrastructure\Messaging" },
        @{ Source = "Frameworks\Redis"; Destination = "Infrastructure\Redis" },
        @{ Source = "Frameworks\AzureKeyVault"; Destination = "Infrastructure\AzureKeyVault" },
        @{ Source = "Entities"; Destination = "Domain" },
        @{ Source = "UseCases"; Destination = "Application" }
    )
    $backendSourceRoot = Join-Path $projectRoot "src\Backend"
    $backendProjectPathMap = @{}
    Get-ChildItem -LiteralPath $backendSourceRoot -Recurse -Filter *.csproj | ForEach-Object {
        $relativeProjectPath = $_.FullName.Substring($backendSourceRoot.Length).TrimStart('\')
        $destinationProjectPath = ConvertTo-BackendLayerPath -RelativePath $relativeProjectPath -Mappings $backendSourcePathMappings
        $backendProjectPathMap[[System.IO.Path]::GetFullPath($_.FullName)] = [System.IO.Path]::GetFullPath((Join-Path $backendSourceRoot $destinationProjectPath))
    }

    foreach ($mapping in $backendSourcePathMappings) {
        $sourceDirectory = Join-Path $backendSourceRoot $mapping.Source
        if (-not (Test-Path -LiteralPath $sourceDirectory -PathType Container)) {
            continue
        }
        $destinationDirectory = Join-Path $backendSourceRoot $mapping.Destination
        $destinationParent = Split-Path $destinationDirectory -Parent
        New-Item -ItemType Directory -Path $destinationParent -Force | Out-Null
        Move-Item -LiteralPath $sourceDirectory -Destination $destinationDirectory
    }

    foreach ($oldProjectPath in @($backendProjectPathMap.Keys)) {
        $newProjectPath = $backendProjectPathMap[$oldProjectPath]
        if (-not (Test-Path -LiteralPath $newProjectPath -PathType Leaf)) {
            throw "No se encontró el proyecto Backend después de moverlo: $newProjectPath"
        }
        [xml]$backendProject = Get-Content -LiteralPath $newProjectPath -Raw
        foreach ($reference in $backendProject.SelectNodes("//ProjectReference")) {
            $oldReferencePath = [System.IO.Path]::GetFullPath((Join-Path (Split-Path $oldProjectPath -Parent) $reference.GetAttribute("Include")))
            if (-not $backendProjectPathMap.ContainsKey($oldReferencePath)) {
                throw "No se encontró el destino de la referencia Backend: $oldReferencePath"
            }
            $newReferencePath = $backendProjectPathMap[$oldReferencePath]
            $fromUri = New-Object System.Uri(((Split-Path $newProjectPath -Parent).TrimEnd('\') + '\'))
            $toUri = New-Object System.Uri($newReferencePath)
            $relativeReference = [System.Uri]::UnescapeDataString($fromUri.MakeRelativeUri($toUri).ToString()).Replace('/', '\')
            $reference.SetAttribute("Include", $relativeReference)
        }
        $backendProject.Save($newProjectPath)
    }

    foreach ($emptyDirectory in @((Join-Path $backendSourceRoot "Adapters"), (Join-Path $backendSourceRoot "Frameworks"))) {
        if ((Test-Path -LiteralPath $emptyDirectory -PathType Container) -and @(Get-ChildItem -LiteralPath $emptyDirectory -Force).Count -eq 0) {
            Remove-Item -LiteralPath $emptyDirectory -Force
        }
    }

    foreach ($module in @(
        @{ Name = "Backend"; OriginalRoot = $backendProjectRoot; FinalSource = (Join-Path $projectRoot "src\Backend") },
        @{ Name = "Frontend"; OriginalRoot = $frontendProjectRoot; FinalSource = (Join-Path $projectRoot "src\Frontend") }
    )) {
        $testProjectRoot = Join-Path $projectRoot ("tests\" + $module.Name)
        $originalTestRoot = Join-Path $module.OriginalRoot "tests"
        Get-ChildItem -Path $testProjectRoot -Recurse -Filter *.csproj | ForEach-Object {
            [xml]$testProject = Get-Content -LiteralPath $_.FullName -Raw
            foreach ($reference in @($testProject.Project.ItemGroup.ProjectReference)) {
                if (-not $reference) {
                    continue
                }
                $originalTestProjectRoot = Join-Path $originalTestRoot "UnitTests"
                $originalReference = [System.IO.Path]::GetFullPath((Join-Path $originalTestProjectRoot $reference.Include))
                $sourcePrefix = (Join-Path $module.OriginalRoot "src").TrimEnd('\') + '\'
                if (-not $originalReference.StartsWith($sourcePrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
                    throw "Referencia de proyecto fuera del código generado: $($reference.Include)"
                }
                $sourceRelativePath = $originalReference.Substring($sourcePrefix.Length)
                if ($module.Name -eq "Backend") {
                    $sourceRelativePath = ConvertTo-BackendLayerPath -RelativePath $sourceRelativePath -Mappings $backendSourcePathMappings
                }
                $finalReference = Join-Path $module.FinalSource $sourceRelativePath
                if (-not (Test-Path -LiteralPath $finalReference)) {
                    throw "No se encontró el proyecto referenciado: $finalReference"
                }
                $fromUri = New-Object System.Uri(((Split-Path $_.FullName -Parent).TrimEnd('\') + '\'))
                $toUri = New-Object System.Uri($finalReference)
                $relativeReference = [System.Uri]::UnescapeDataString($fromUri.MakeRelativeUri($toUri).ToString()).Replace('/', '\')
                $reference.Include = $relativeReference
            }
            $testProject.Save($_.FullName)
        }

        $originalDocumentation = Join-Path $module.OriginalRoot "documentation"
        if (Test-Path -LiteralPath $originalDocumentation) {
            Copy-Item -Path (Join-Path $originalDocumentation "*") -Destination (Join-Path $projectRoot ("documentation\" + $module.Name)) -Recurse -Force
            Get-ChildItem -Path (Join-Path $projectRoot ("documentation\" + $module.Name)) -Recurse -File | ForEach-Object {
                $content = Get-Content -LiteralPath $_.FullName -Raw
                $content = $content.Replace("src/", "src/$($module.Name)/").Replace("src\", "src\$($module.Name)\")
                if ($module.Name -eq "Frontend") {
                    $content = $content.Replace("src/Frontend/Application/Validators", "src/Backend/UseCases/Validators")
                    $content = $content.Replace("src\Frontend\Application\Validators", "src\Backend\UseCases\Validators")
                    $content = $content.Replace("$baseProjectName.Frontend.Validators", "$baseProjectName.Validators")
                }
                Set-Content -LiteralPath $_.FullName -Value $content
            }
        }
    }

    $backendModelsProject = Join-Path $projectRoot "src\Backend\UseCases\Models\$baseProjectName.Models.csproj"
    $backendValidatorsProject = Join-Path $projectRoot "src\Backend\UseCases\Validators\$baseProjectName.Validators.csproj"
    $frontendValidatorsProject = Join-Path $projectRoot "src\Frontend\Application\Validators\$baseProjectName.Frontend.Validators.csproj"
    $frontendViewModelsProject = Join-Path $projectRoot "src\Frontend\Infrastructure\ViewModels\$baseProjectName.Frontend.ViewModels.csproj"
    $frontendWebApiProject = Join-Path $projectRoot "src\Frontend\Infrastructure\WebApi\$baseProjectName.Frontend.WebApi.csproj"
    $frontendIocProject = Join-Path $projectRoot "src\Frontend\Web\IoC\$baseProjectName.Frontend.IoC.csproj"
    $frontendTestsProject = Join-Path $projectRoot "tests\Frontend\UnitTests\$baseProjectName.Frontend.UnitTests.csproj"
    foreach ($requiredProject in @($backendModelsProject, $backendValidatorsProject, $frontendValidatorsProject, $frontendViewModelsProject, $frontendWebApiProject, $frontendIocProject, $frontendTestsProject)) {
        if (-not (Test-Path -LiteralPath $requiredProject -PathType Leaf)) {
            throw "No se encontró un proyecto requerido para compartir modelos y validadores: $requiredProject"
        }
    }

    foreach ($project in @($frontendIocProject, $frontendTestsProject)) {
        dotnet remove $project reference $frontendValidatorsProject
        if ($LASTEXITCODE -ne 0) {
            throw "No se pudo quitar la referencia al validador duplicado: $project"
        }
    }
    Remove-Item -LiteralPath (Split-Path $frontendValidatorsProject -Parent) -Recurse -Force

    $frontendIocUsings = Join-Path (Split-Path $frontendIocProject -Parent) "GlobalUsings.cs"
    if (-not (Test-Path -LiteralPath $frontendIocUsings -PathType Leaf)) {
        throw "No se encontró el archivo GlobalUsings del frontend: $frontendIocUsings"
    }
    $usingsContent = Get-Content -LiteralPath $frontendIocUsings -Raw
    $usingsContent = $usingsContent.Replace("$baseProjectName.Frontend.Validators", "$baseProjectName.Validators")
    Set-Content -LiteralPath $frontendIocUsings -Value $usingsContent

    foreach ($reference in @(
        @{ Project = $frontendViewModelsProject; Reference = $backendModelsProject },
        @{ Project = $frontendViewModelsProject; Reference = $backendValidatorsProject },
        @{ Project = $frontendWebApiProject; Reference = $backendModelsProject },
        @{ Project = $frontendIocProject; Reference = $backendValidatorsProject }
    )) {
        dotnet add $reference.Project reference $reference.Reference
        if ($LASTEXITCODE -ne 0) {
            throw "No se pudo compartir el proyecto $($reference.Reference) con $($reference.Project)"
        }
    }

    foreach ($fileName in @(".gitignore", ".gitattributes", ".editorconfig")) {
        $sourceFile = Join-Path $backendProjectRoot $fileName
        if (-not (Test-Path -LiteralPath $sourceFile)) {
            $sourceFile = Join-Path $frontendProjectRoot $fileName
        }
        if (Test-Path -LiteralPath $sourceFile) {
            Copy-Item -LiteralPath $sourceFile -Destination (Join-Path $projectRoot $fileName) -Force
        }
    }
    $skillsDirectory = Join-Path $frontendProjectRoot "skills"
    if (Test-Path -LiteralPath $skillsDirectory) {
        Copy-Item -Path $skillsDirectory -Destination $projectRoot -Recurse -Force
    }

    foreach ($module in @(
        @{ Name = "Backend"; RelativeRoot = "src\Backend" },
        @{ Name = "Frontend"; RelativeRoot = "src\Frontend" }
    )) {
        $moduleSourceRoot = Join-Path $projectRoot $module.RelativeRoot
        Get-ChildItem -Path $moduleSourceRoot -Recurse -File | Where-Object {
            $_.Name -eq "Dockerfile" -or $_.Extension -in @(".sh", ".yml", ".yaml", ".md")
        } | ForEach-Object {
            $content = Get-Content -LiteralPath $_.FullName -Raw
            $modulePath = $module.RelativeRoot.Replace('\', '/')
            $content = $content.Replace("src/", "$modulePath/").Replace("src\", "$($module.RelativeRoot)\")
            Set-Content -LiteralPath $_.FullName -Value $content
        }
    }

    $readme = @'
# {0}

Solución con Backend ASP.NET Core y Frontend Blazor WebAssembly con Bootstrap.
El Frontend reutiliza los DTOs/responses de `Backend/UseCases/Models` y los validadores de `Backend/UseCases/Validators`.

## Estructura

- `src/Backend/`: API y capas de Clean Architecture.
- `src/Frontend/`: aplicación Blazor y sus capas.
- `tests/Backend/` y `tests/Frontend/`: pruebas de cada módulo.
- `documentation/Backend/` y `documentation/Frontend/`: documentación de cada scaffold.

## Ejecutar

Abre el archivo de solución y ejecuta los proyectos correspondientes desde Visual Studio o usa:

```powershell
dotnet run --project src/Backend/Frameworks/WebApi
dotnet run --project src/Frontend/Web/Client
```
'@ -f $baseProjectName
    Set-Content -LiteralPath (Join-Path $projectRoot "README.md") -Value $readme

    Push-Location $projectRoot
    try {
        $solutionProjects = @(Get-ChildItem -Path "src", "tests" -Recurse -Filter *.csproj)
        $duplicateProjectFiles = @($solutionProjects | Group-Object Name | Where-Object { $_.Count -gt 1 })
        if ($duplicateProjectFiles.Count -gt 0) {
            $duplicateNames = ($duplicateProjectFiles | ForEach-Object { $_.Name }) -join ", "
            throw "Hay nombres de archivo .csproj duplicados en la solución: $duplicateNames"
        }

        dotnet new sln -n $baseProjectName
        if ($LASTEXITCODE -ne 0) {
            throw "No se pudo crear la solución."
        }
        $solutionFile = Get-ChildItem -LiteralPath $projectRoot -File -Filter "$baseProjectName.sln*" | Select-Object -First 1
        if (-not $solutionFile) {
            throw "No se encontró el archivo de solución de $baseProjectName."
        }

        if ($solutionFile.Extension -eq ".slnx") {
            [xml]$solutionDocument = Get-Content -LiteralPath $solutionFile.FullName -Raw
            $solutionFolders = @{}
            foreach ($folderName in @(
                "/src/",
                "/src/Backend/",
                "/src/Frontend/",
                "/tests/",
                "/tests/Backend/",
                "/tests/Frontend/"
            )) {
                $folderNode = $solutionDocument.CreateElement("Folder")
                $folderNode.SetAttribute("Name", $folderName)
                [void]$solutionDocument.DocumentElement.AppendChild($folderNode)
                $solutionFolders[$folderName] = $folderNode
            }

            foreach ($solutionProject in $solutionProjects) {
                $projectUri = New-Object System.Uri($solutionProject.FullName)
                $rootUri = New-Object System.Uri($projectRoot.TrimEnd('\') + '\')
                $relativeProjectPath = [System.Uri]::UnescapeDataString($rootUri.MakeRelativeUri($projectUri).ToString())
                $solutionFolderName = switch -Regex ($relativeProjectPath) {
                    '^src/Backend/' { "/src/Backend/"; break }
                    '^src/Frontend/' { "/src/Frontend/"; break }
                    '^tests/Backend/' { "/tests/Backend/"; break }
                    '^tests/Frontend/' { "/tests/Frontend/"; break }
                    default { throw "No se pudo determinar la carpeta de solución para: $relativeProjectPath" }
                }
                $projectNode = $solutionDocument.CreateElement("Project")
                $projectNode.SetAttribute("Path", $relativeProjectPath)
                [void]$solutionFolders[$solutionFolderName].AppendChild($projectNode)
            }
            $solutionDocument.Save($solutionFile.FullName)
        }
        else {
            foreach ($solutionProject in $solutionProjects) {
                $projectUri = New-Object System.Uri($solutionProject.FullName)
                $rootUri = New-Object System.Uri($projectRoot.TrimEnd('\') + '\')
                $relativeProjectPath = [System.Uri]::UnescapeDataString($rootUri.MakeRelativeUri($projectUri).ToString())
                $solutionFolder = switch -Regex ($relativeProjectPath) {
                    '^src/Backend/' { "src/Backend"; break }
                    '^src/Frontend/' { "src/Frontend"; break }
                    '^tests/Backend/' { "tests/Backend"; break }
                    '^tests/Frontend/' { "tests/Frontend"; break }
                    default { throw "No se pudo determinar la carpeta de solución para: $relativeProjectPath" }
                }
                dotnet sln $solutionFile.FullName add $solutionProject.FullName --solution-folder $solutionFolder --include-references false
                if ($LASTEXITCODE -ne 0) {
                    throw "No se pudo agregar el proyecto a la solución: $($solutionProject.FullName)"
                }
            }
        }
        dotnet restore
        if ($LASTEXITCODE -ne 0) {
            throw "Falló la restauración de paquetes para la solución combinada."
        }
    }
    finally {
        Pop-Location
    }

    Write-Host "Solución combinada creada en: $projectRoot" -ForegroundColor Green
}
finally {
    if (Test-Path -LiteralPath $stageRoot) {
        Remove-Item -LiteralPath $stageRoot -Recurse -Force
    }
}