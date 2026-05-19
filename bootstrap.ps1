# bootstrap.ps1 — à sourcer en début de session DBT
# Usage : . .\bootstrap.ps1   (note le point + espace : c'est "dot-sourcing")

Get-Content "$PSScriptRoot\.env" | ForEach-Object {
    if ($_ -match "^\s*([^#][^=]+)=(.*)$") {
        $name = $matches[1].Trim()
        $value = $matches[2].Trim()
        [Environment]::SetEnvironmentVariable($name, $value, "Process")
    }
}
Write-Host "✅ Variables .env chargées (DBT_PASSWORD, AIRBYTE_PASSWORD, DS_PASSWORD)" -ForegroundColor Green