<# 
.SYNOPSIS
    Sincroniza carpetas de ofertas de empleo y convocatorias a Google Drive
.DESCRIPTION
    Usa rclone para subir archivos a la carpeta compartida:
    https://drive.google.com/drive/folders/1DcbMAko29gDg1ppl-_P_H_x-X2lIcAqq
.NOTES
    Ejecuta en PowerShell como administrador la primera vez para instalar rclone
#>

# Configuración
$SourceJobOffers = "F:\busqueda de trabajo\Openclaw\Ofertas de empleo"
$SourceConvocatorias = "F:\busqueda de trabajo\Openclaw\convocatorias"
$RemoteName = "gdrive-busqueda-trabajo2"
$DriveFolderId = "1DcbMAko29gDg1ppl-_P_H_x-X2lIcAqq"

Write-Host "=== Sincronización a Google Drive ===" -ForegroundColor Cyan
Write-Host "Carpeta origen ofertas: $SourceJobOffers"
Write-Host "Carpeta origen convocatorias: $SourceConvocatorias"
Write-Host "Remote: $RemoteName"
Write-Host "Carpeta Drive ID: $DriveFolderId"
Write-Host ""

# Verificar si rclone está instalado
if (-not (Get-Command rclone -ErrorAction SilentlyContinue)) {
    Write-Warning "rclone no está instalado."
    Write-Host "Descargando rclone desde rclone.org..." -ForegroundColor Yellow
    
    $rcloneUrl = "https://downloads.rclone.org/rclone-current-windows-amd64.zip"
    $tempZip = "$env:TEMP\rclone.zip"
    $extractDir = "$env:TEMP\rclone"
    
    try {
        Invoke-WebRequest -Uri $rcloneUrl -OutFile $tempZip -UseBasicParsing
        Expand-Archive -Path $tempZip -DestinationPath $extractDir -Force
        
        # Encontrar rclone.exe en el directorio extraído
        $rcloneExe = Get-ChildItem -Path $extractDir -Recurse -Filter "rclone.exe" | Select-Object -First 1
        if ($rcloneExe) {
            # Copiar a una ubicación en PATH (ej. $env:USERPROFILE\bin)
            $binDir = "$env:USERPROFILE\bin"
            if (-not (Test-Path $binDir)) { New-Item -ItemType Directory -Path $binDir | Out-Null }
            Copy-Item -Path $rcloneExe.FullName -Destination "$binDir\rclone.exe" -Force
            
            # Añadir al PATH de la sesión actual
            $env:PATH += ";$binDir"
            
            # Persistir en PATH del usuario
            $userPath = [Environment]::GetEnvironmentVariable("PATH", "User")
            if ($userPath -notlike "*$binDir*") {
                [Environment]::SetEnvironmentVariable("PATH", "$userPath;$binDir", "User")
                Write-Host "Añadido $binDir al PATH de usuario. Reinicia PowerShell para que surta efecto." -ForegroundColor Cyan
            }
            
            Write-Host "rclone instalado en $binDir\rclone.exe" -ForegroundColor Green
        } else {
            Write-Error "No se encontró rclone.exe en el archivo descargado."
            exit 1
        }
    } catch {
        Write-Error "Falló la descarga/instalación automática: $_"
        Write-Host "Instala manualmente desde: https://rclone.org/downloads/" -ForegroundColor Red
        exit 1
    } finally {
        if (Test-Path $tempZip) { Remove-Item $tempZip -Force }
        if (Test-Path $extractDir) { Remove-Item $extractDir -Recurse -Force }
    }
}

# Verificar si el remote ya existe
$remotes = rclone listremotes
if ($remotes -notcontains "${RemoteName}:") {
    Write-Host "Configurando remote de Google Drive..." -ForegroundColor Yellow
    Write-Host "Se abrirá el navegador para autorizar acceso a tu Drive." -ForegroundColor Cyan
    rclone config create $RemoteName drive config_is_local=false scope=drive
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Falló la configuración de rclone."
        exit 1
    }
    Write-Host "Remote configurado." -ForegroundColor Green
} else {
    Write-Host "Remote '$($RemoteName)' ya existe." -ForegroundColor Green
}

# Función para sincronizar una carpeta
function Sync-Folder {
    param(
        [string]$SourcePath,
        [string]$DestSubfolder
    )
    
    if (-not (Test-Path $SourcePath)) {
        Write-Warning "No existe: $SourcePath"
        return
    }
    
    # Usar --drive-root-folder-id para sincronizar dentro de la carpeta compartida
    $rcloneArgs = @(
        "sync", $SourcePath, "${RemoteName}:$DestSubfolder",
        "--progress",
        "--transfers", "4",
        "--checksum",
        "--drive-chunk-size", "64M",
        "--drive-root-folder-id", $DriveFolderId,
        "--exclude", "*.tmp",
        "--exclude", "~$*"
    )
    
    Write-Host "Sincronizando: $SourcePath -> $DestSubfolder (en carpeta $DriveFolderId)" -ForegroundColor Cyan
    
    & $env:USERPROFILE\bin\rclone.exe @rcloneArgs
    
    if ($LASTEXITCODE -eq 0) {
        Write-Host "✅ Sincronizado: $DestSubfolder" -ForegroundColor Green
    } else {
        Write-Error "❌ Error sincronizando: $DestSubfolder"
    }
}

# Sincronizar ambas carpetas (dentro de la carpeta compartida)
Sync-Folder -SourcePath $SourceJobOffers -DestSubfolder "Ofertas de empleo"
Sync-Folder -SourcePath $SourceConvocatorias -DestSubfolder "convocatorias"

Write-Host "" -ForegroundColor Cyan
Write-Host "=== Completado ===" -ForegroundColor Cyan
Write-Host "Verifica en: https://drive.google.com/drive/folders/$DriveFolderId" -ForegroundColor Cyan

# Pausa para ver resultado si se ejecuta con doble clic
if ($MyInvocation.MyCommand.CommandType -eq "ExternalScript") {
    Read-Host "Presiona Enter para cerrar"
}