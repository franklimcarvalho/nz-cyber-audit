# Remove a tarefa de monitoramento automático da Central.
$ErrorActionPreference = 'Stop'
try {
    Unregister-ScheduledTask -TaskName 'NZ Cyber Audit Central Monitor' -Confirm:$false -ErrorAction Stop
    Write-Host 'Monitoramento automático removido.'
} catch {
    Write-Host 'A tarefa de monitoramento não estava instalada.'
}
