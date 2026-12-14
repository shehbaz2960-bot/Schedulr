$ErrorActionPreference = "Stop"

$AgentDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Split-Path -Parent $AgentDir
$Python = Join-Path $AgentDir ".venv\Scripts\python.exe"
$Config = Join-Path $RepoRoot "supabase.config.json"

if (-not (Test-Path $Python)) {
    throw "Python environment not found. Create monitor_agent\.venv and install requirements first."
}

if (-not (Test-Path $Config)) {
    throw "supabase.config.json was not found in the repository root. Create it locally with your Supabase URL and publishable key."
}

Push-Location $AgentDir
try {
    & $Python -m pip install -r ".\requirements-build.txt"
    if ($LASTEXITCODE -ne 0) {
        throw "Could not install the Windows build requirements."
    }

    & $Python -m PyInstaller --noconfirm --clean --onefile --windowed `
        --name "SchedulrAgent" `
        --hidden-import "keyring.backends.Windows" `
        --collect-submodules "keyring.backends" `
        ".\gui_agent.py"
    if ($LASTEXITCODE -ne 0) {
        throw "PyInstaller could not build SchedulrAgent.exe."
    }

    $DistDir = Join-Path $AgentDir "dist"
    Copy-Item $Config (Join-Path $DistDir "supabase.config.json") -Force
    Write-Host ""
    Write-Host "Build complete:"
    Write-Host (Join-Path $DistDir "SchedulrAgent.exe")
    Write-Host (Join-Path $DistDir "supabase.config.json")
}
finally {
    Pop-Location
}
