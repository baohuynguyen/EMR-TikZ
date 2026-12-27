# Run with PowerShell in the project folder. No external output directories.
param([switch]$Automatic)
$ErrorActionPreference = 'Stop'
Push-Location -LiteralPath $PSScriptRoot
$oldTemp = $env:TEMP
$oldTmp = $env:TMP
try {
    New-Item -Force -ItemType Directory -Path build | Out-Null
    $env:TEMP = $env:TMP = (Resolve-Path build).Path
    function Invoke-EmrCompile([string]$Engine, [string]$Source, [string]$Destination) {
        $name = [IO.Path]::GetFileNameWithoutExtension($Source)
        Write-Host "$Engine $Source"
        & $Engine -interaction=nonstopmode -halt-on-error -file-line-error -output-directory=build $Source > "build/$name.console.txt"
        if ($LASTEXITCODE -ne 0) {
            Get-Content "build/$name.console.txt" -Tail 30
            throw "Cannot compile $Source"
        }
        if (Select-String -Quiet -Path "build/$name.log" -Pattern 'Overfull|Missing character:') {
            throw "Check layout in build/$name.log"
        }
        if ($Destination) { Copy-Item -LiteralPath "build/$name.pdf" -Destination $Destination -Force }
    }
    if ($Automatic) {
        Invoke-EmrCompile lualatex tests/auto-layout.tex ''
        Invoke-EmrCompile lualatex auto.tex './'
        Invoke-EmrCompile lualatex documentation/Spacing.tex documentation/
        Invoke-EmrCompile lualatex documentation/Relative-placement.tex documentation/
        & ./package-overleaf.ps1
        return
    }
    Invoke-EmrCompile pdflatex tests/geometry.tex ''
    Invoke-EmrCompile pdflatex tests/All-EMR-pictograms.tex tests/
    foreach ($source in Get-ChildItem -File -Path examples/*.tex) {
        Invoke-EmrCompile pdflatex "examples/$($source.Name)" examples/
    }
    Invoke-EmrCompile pdflatex main.tex './'
    Invoke-EmrCompile xelatex documentation/EMR-manual.tex documentation/
} finally {
    $env:TEMP = $oldTemp
    $env:TMP = $oldTmp
    Pop-Location
}
