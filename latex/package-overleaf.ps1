# Package only the sources needed for a new Overleaf project.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$files = [ordered]@{
    'LICENSE' = '../LICENSE'
    'main.tex' = 'auto.tex'
    'emr.sty' = 'emr.sty'
    'emr-layout.lua' = 'emr-layout.lua'
    'auto/Buck.tex' = 'auto/Buck.tex'
    'auto/BuckInline.tex' = 'auto/BuckInline.tex'
    'auto/Parallel.tex' = 'auto/Parallel.tex'
    'auto/ManualOffsets.tex' = 'auto/ManualOffsets.tex'
    'manual/Buck.tex' = 'manual/Buck.tex'
    'manual/BuckInline.tex' = 'manual/BuckInline.tex'
    'manual/Parallel.tex' = 'manual/Parallel.tex'
    'manual/ManualOffsets.tex' = 'manual/ManualOffsets.tex'
    'README.md' = 'auto/README.md'
}
$build = Join-Path $PSScriptRoot 'build'
New-Item -ItemType Directory -Force -Path $build | Out-Null
$zip = Join-Path $build 'EMR-Overleaf.zip'
$stream = [IO.File]::Create($zip)
try {
    $archive = [IO.Compression.ZipArchive]::new($stream, [IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($name in $files.Keys) {
            $source = Join-Path $PSScriptRoot $files[$name]
            [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $source, $name) | Out-Null
        }
    } finally {
        $archive.Dispose()
    }
} finally {
    $stream.Dispose()
}
Copy-Item -LiteralPath $zip -Destination $PSScriptRoot -Force
