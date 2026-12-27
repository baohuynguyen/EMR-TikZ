# Run both the layout tests and the optional pdfLaTeX integration checks.
$ErrorActionPreference = 'Stop'
Push-Location -LiteralPath $PSScriptRoot
try {
    python -B -m unittest discover -s tests -v
    if ($LASTEXITCODE -ne 0) { throw 'Layout tests failed' }
    $inputs = (Get-ChildItem -File -Path 'MyDiagram.tex','examples/*.tex','examples/*.json').FullName
    python -B emr_layout.py --pdf @inputs
    if ($LASTEXITCODE -ne 0) { throw 'Example compilation failed' }
    foreach ($source in $inputs) {
        $stem = [IO.Path]::GetFileNameWithoutExtension($source)
        if (Select-String -LiteralPath "build/$stem/$stem.log" -Quiet -Pattern 'Overfull|Missing character:|^!') {
            throw "Check the PDF log for $stem"
        }
    }
} finally {
    Pop-Location
}
