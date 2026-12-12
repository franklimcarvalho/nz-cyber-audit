# NZ CYBER AUDIT 5.3 PRO - autoteste (não altera nada fora da pasta temporária)
$ErrorActionPreference = 'Continue'
$root = $PSScriptRoot
$passed = 0; $failed = 0
function Check($Name, $Condition, $Detail = '') {
    if ($Condition) { $script:passed++; Write-Host "[OK]    $Name" -ForegroundColor Green }
    else { $script:failed++; Write-Host "[FALHA] $Name $Detail" -ForegroundColor Red }
}

Write-Host '=== NZ CYBER AUDIT 5.3 PRO - AUTOTESTE ==='
$required = @('NZ-CYBER-AUDIT.ps1', 'Auditor\NZCA-Core.ps1', 'Agent\NZCA-Agent.ps1',
    'Central\Monitor-Core.ps1', 'Central\config\endpoints.json', 'LEIA-ME-PRIMEIRO.txt')
foreach ($f in $required) { Check "Arquivo presente: $f" (Test-Path -LiteralPath (Join-Path $root $f)) }

foreach ($f in (Get-ChildItem -LiteralPath $root -Recurse -Filter '*.ps1')) {
    $tokens = $null; $errors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tokens, [ref]$errors)
    Check "Sintaxe: $($f.Name)" (-not $errors -or $errors.Count -eq 0) `
        $(if ($errors) { ($errors | ForEach-Object { $_.Message }) -join '; ' } else { '' })
}

. (Join-Path $root 'Auditor\NZCA-Core.ps1')
try {
    $range = ConvertTo-NZNetworkRange '192.168.1.0/30'
    Check 'Cálculo de faixa de rede' (@($range).Count -eq 2)
} catch { Check 'Cálculo de faixa de rede' $false $_.Exception.Message }
try { ConvertTo-NZNetworkRange '10.0.0.0/8' | Out-Null; Check 'Rejeita faixa gigante' $false }
catch { Check 'Rejeita faixa gigante' $true }

try {
    $endpoints = Get-NZEndpoints
    Check 'Cadastro de clientes legível' ($true) ''
    Write-Host ("        computadores cadastrados: {0}" -f @($endpoints).Count)
} catch { Check 'Cadastro de clientes legível' $false $_.Exception.Message }

try {
    $mock = [pscustomobject]@{
        Schema = 'NZCA-5.3'; CollectedAt = '2026-01-01 10:00:00'; ComputerName = 'PC-AUTOTESTE'
        ClientName = 'Cliente Teste'; Technician = 'Autoteste'; ServiceOrder = '000'
        User = 'teste'; IsAdmin = $true; Score = 80; Grade = 'Bom'
        FindingCounts = [pscustomobject]@{ Critico = 0; Alto = 0; Medio = 1; Baixo = 0; Info = 0 }
        OS = [pscustomobject]@{ Caption = 'Windows 11'; Version = '10.0'; Build = '26100' }
        Findings = @([pscustomobject]@{ Severity = 'Medio'; Category = 'Teste'; Code = 'TEST'
            Title = 'Item de teste <b>'; Detail = 'detalhe'; Recommendation = 'nenhuma' })
        NotChecked = @(); LocalUsers = @(); LocalAdmins = @(); RemoteAccessSoftware = @()
        Startup = @(); ScheduledTasks = @(); Software = @(); RunningServices = @()
        Network = [pscustomobject]@{ ListeningPorts = @(); EstablishedConnections = @(); Shares = @() }
    }
    $tmpDir = Join-Path $env:TEMP ('nzca-autoteste-' + [guid]::NewGuid().ToString('N'))
    $files = Export-NZReport $mock -Directory $tmpDir
    Check 'Geração de relatório (4 arquivos)' (@($files).Count -eq 4 -and @($files | Where-Object { Test-Path $_ }).Count -eq 4)
    $html = Get-Content (@($files | Where-Object { $_ -like '*.html' })[0]) -Raw
    Check 'Relatório HTML sem injeção de código' ($html -notmatch 'Item de teste <b>')
    Check 'Relatório HTML traz o Plano de ação' ($html -match 'Plano de a')
    $resumo = Get-Content (@($files | Where-Object { $_ -like '*-resumo.txt' })[0]) -Raw
    Check 'Resumo em texto traz o Plano de ação' ($resumo -match 'PLANO DE A')
    Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
} catch { Check 'Geração de relatório' $false $_.Exception.Message }

try {
    function New-MockFp($DiskSerial, $MachineGuid, $Uuid) {
        $ids = [ordered]@{}
        foreach ($k in $script:NZIdLabels.Keys) {
            $v = switch ($k) { 'DiskSerial' { $DiskSerial } 'MachineGuid' { $MachineGuid }
                'SystemUuid' { $Uuid }
                { $_ -in @('BaseboardSerial','BiosSerial','TpmEkHash','MacAddresses') } { "$k-$Uuid" }
                default { "valor-$k" } }
            $sha = [Security.Cryptography.SHA256]::Create()
            $hash = ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($v)))).Replace('-','').ToLowerInvariant()
            $ids[$k] = [pscustomobject]@{ Present = $true; Hash = $hash; Masked = '...' + $v.Substring($v.Length - 4) }
        }
        [pscustomobject]@{ Schema = 'NZCA-FP-1.0'; ComputerName = 'PC-TESTE'
            CollectedAt = '2026-01-01 10:00:00'; Identifiers = [pscustomobject]$ids }
    }
    $fpA = New-MockFp 'DISCO-1111' 'guid-aaaa' 'uuid-1111'
    $same = Compare-NZFingerprints -Baseline $fpA -Current $fpA
    Check 'Clonagem: mesmo PC sem sinais' ($same.Score -eq 0)
    $clonedDisk = Compare-NZFingerprints -Baseline $fpA -Current (New-MockFp 'DISCO-9999' 'guid-aaaa' 'uuid-1111')
    Check 'Clonagem: disco trocado com mesma identidade detectado' ($clonedDisk.Score -ge 30 -and $clonedDisk.Patterns.Count -ge 1)
    $pair = Compare-NZClonePair -A $fpA -B (New-MockFp 'DISCO-9999' 'guid-aaaa' 'uuid-9999')
    Check 'Clonagem: dois PCs com identidade duplicada detectados' ($pair.Score -ge 50 -and $pair.Verdict -match 'clonada')
} catch { Check 'Comparações de clonagem' $false $_.Exception.Message }

try {
    $mockReport = [pscustomobject]@{ Findings = @(
        [pscustomobject]@{ Code = 'REALTIME_OFF'; Title = 'Tempo real desligado' },
        [pscustomobject]@{ Code = 'FIREWALL_OFF'; Title = 'Firewall desligado' },
        [pscustomobject]@{ Code = 'BITLOCKER_OFF'; Title = 'BitLocker desligado' }) }
    $plan = Get-NZFixPlan -Report $mockReport
    $safe = @($plan | Where-Object { $_.Risk -eq 'Segura' }).Count
    $guided = @($plan | Where-Object { $_.Type -eq 'Guiada' }).Count
    Check 'Correções: plano separa seguras e guiadas' (@($plan).Count -eq 3 -and $safe -eq 2 -and $guided -eq 1)
} catch { Check 'Correções: plano' $false $_.Exception.Message }

try {
    $repairRoot = Join-Path $env:TEMP ('nzca-reparo-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path (Join-Path $repairRoot 'Central\config') -Force | Out-Null
    'corrompido{' | Set-Content -LiteralPath (Join-Path $repairRoot 'Central\config\endpoints.json')
    $health = Test-NZSelfHealth -RootPath $repairRoot
    $repair = Invoke-NZSelfRepair -Checks $health -RootPath $repairRoot
    $cfg = Get-Content -LiteralPath (Join-Path $repairRoot 'Central\config\endpoints.json') -Raw | ConvertFrom-Json
    Check 'Autorreparo: cadastro corrompido recriado com backup' `
        (@($repair | Where-Object { -not $_.Success }).Count -eq 0 -and @($cfg.endpoints).Count -eq 1)
    Remove-Item -LiteralPath $repairRoot -Recurse -Force -ErrorAction SilentlyContinue
} catch { Check 'Autorreparo' $false $_.Exception.Message }

try {
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'Testar-Malware.ps1')
    Check 'Malware Detector: testes internos' ($LASTEXITCODE -eq 0)
} catch { Check 'Malware Detector: testes internos' $false $_.Exception.Message }

try {
    $muse = Join-Path $root 'MUSE-IA'
    $museFiles = @(Get-ChildItem -LiteralPath $muse -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne 'LEIA-ME.txt' })
    if ($museFiles.Count -eq 0) { Write-Host '[AVISO] MUSE-IA: pasta ainda vazia (copie o conteúdo do MUSE IA para ela).' -ForegroundColor Yellow }
    else { Check ("MUSE-IA: {0} arquivo(s) encontrado(s)" -f $museFiles.Count) $true }
} catch { Check 'MUSE-IA' $false $_.Exception.Message }

try {
    $integrity = Test-NZIntegrity -Root $root
    $bad = @($integrity | Where-Object { $_.Status -ne 'OK' })
    Check ("Integridade dos arquivos ({0} conferidos)" -f @($integrity).Count) ($bad.Count -eq 0) `
        (($bad | ForEach-Object { "$($_.File): $($_.Status)" }) -join '; ')
} catch { Check 'Integridade dos arquivos' $false $_.Exception.Message }

Write-Host ''
Write-Host ("Resultado: {0} OK, {1} falha(s)." -f $passed, $failed)
if ($failed -gt 0) { exit 1 } else { exit 0 }
