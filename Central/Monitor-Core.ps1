# NZ CYBER AUDIT 5.3 PRO - ciclo de monitoramento (uso pela tarefa agendada ou manual)
# Audita os computadores ativos de Central\config\endpoints.json em paralelo,
# com tempo limite por máquina e alertas sem duplicar.
[CmdletBinding()]
param(
    [ValidateRange(30, 900)][int]$TimeoutSeconds = 180,
    [ValidateRange(1, 32)][int]$MaxParallel = 8
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\Auditor\NZCA-Core.ps1')

$endpoints = @(Get-NZEndpoints | Where-Object { $_.Enabled })
if ($endpoints.Count -eq 0) {
    Write-Host 'Nenhum computador ativo em Central\config\endpoints.json. Cadastre na aba Clientes do painel.'
    exit 0
}
$results = Invoke-NZMonitorCycle -Endpoints $endpoints -TimeoutSeconds $TimeoutSeconds -MaxParallel $MaxParallel
$results | Format-Table Computer, Group, Status, Score, Grade, NewAlerts, Resolved -AutoSize
$failures = @($results | Where-Object { $_.Status -ne 'OK' })
if ($failures.Count -gt 0) {
    Write-Host ("{0} computador(es) com falha neste ciclo. Detalhes em Data\Reports\latest-status.csv" -f $failures.Count)
    exit 1
}
exit 0
