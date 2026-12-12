# Instala o monitoramento automático na Central (tarefa agendada).
# Padrão: roda com o seu usuário, quando você está logado, usando suas credenciais
# de rede para falar com os computadores dos clientes via WinRM.
# -RunAsSystem: roda como SYSTEM (útil em domínio, se os endpoints aceitarem a conta do computador).
[CmdletBinding()]
param(
    [ValidateRange(5, 1440)][int]$IntervalMinutes = 15,
    [switch]$RunAsSystem
)
$ErrorActionPreference = 'Stop'
$script = Join-Path $PSScriptRoot 'Monitor-Core.ps1'
$action = New-ScheduledTaskAction -Execute 'PowerShell.exe' `
    -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$script`""
$trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) `
    -RepetitionInterval (New-TimeSpan -Minutes $IntervalMinutes) `
    -RepetitionDuration (New-TimeSpan -Days 3650)
if ($RunAsSystem) {
    $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
} else {
    $principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Highest
}
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -MultipleInstances IgnoreNew `
    -ExecutionTimeLimit (New-TimeSpan -Hours 2)
Register-ScheduledTask -TaskName 'NZ Cyber Audit Central Monitor' -Action $action -Trigger $trigger `
    -Principal $principal -Settings $settings `
    -Description 'Ciclos de auditoria defensiva NZ CYBER AUDIT (somente leitura)' -Force | Out-Null
Write-Host "Monitoramento instalado: ciclo a cada $IntervalMinutes min." -ForegroundColor Green
if (-not $RunAsSystem) {
    Write-Host 'Ele roda enquanto você estiver logado neste computador.'
}
Write-Host 'Para remover: Central\Uninstall-MonitorTask.ps1'
