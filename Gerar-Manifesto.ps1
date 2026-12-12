# NZ CYBER AUDIT 5.3 PRO - regenera o MANIFEST.sha256 (rode depois de alterar/adicionar arquivos)
$root = $PSScriptRoot
$out = Join-Path $root 'MANIFEST.sha256'
$lines = foreach ($f in (Get-ChildItem -LiteralPath $root -Recurse -File | Sort-Object FullName)) {
    $rel = ($f.FullName.Substring($root.Length).TrimStart('\', '/')) -replace '\\', '/'
    if ($f.Name -in @('MANIFEST.sha256', '.gitkeep', 'endpoints.json')) { continue }
    if ($rel -match '^(Reports|Data)/') { continue }
    '{0}  {1}' -f (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash.ToLowerInvariant(), $rel
}
Set-Content -LiteralPath $out -Value $lines -Encoding ASCII
Write-Host ("Manifesto gerado com {0} arquivos." -f @($lines).Count)
