# NZ CYBER AUDIT 5.3 PRO - coletor local (agente)
# Windows PowerShell 5.1+ / Windows 10 e 11.
# Somente leitura: não altera configurações, não encerra processos, não apaga arquivos.
# Execute como Administrador para o inventário completo.
[CmdletBinding()]
param(
    [ValidateSet('Collect','Fingerprint','Snapshot','Install','Uninstall')][string]$Mode = 'Collect',
    [ValidateSet('Quick','Full')][string]$Profile = 'Full',
    [ValidateRange(5,1440)][int]$IntervalMinutes = 15,
    [string]$OutputPath = "$env:ProgramData\NZCyberAudit\snapshot.json",
    [string]$InstallPath = "$env:ProgramData\NZCyberAudit"
)
$ErrorActionPreference = 'SilentlyContinue'

$script:Findings = New-Object System.Collections.ArrayList
$script:NotChecked = New-Object System.Collections.ArrayList

function Add-Finding {
    param(
        [ValidateSet('Critico','Alto','Medio','Baixo','Info')][string]$Severity,
        [string]$Category, [string]$Code, [string]$Title, [string]$Detail, [string]$Recommendation
    )
    [void]$script:Findings.Add([pscustomobject]@{
        Severity = $Severity; Category = $Category; Code = $Code
        Title = $Title; Detail = $Detail; Recommendation = $Recommendation
    })
}
function Add-NotChecked([string]$What) { [void]$script:NotChecked.Add($What) }
function To-Iso($Value) {
    if ($null -eq $Value) { return $null }
    try { return ([datetime]$Value).ToString('yyyy-MM-dd HH:mm:ss') } catch { return [string]$Value }
}
function Days-Since($Value) {
    if ($null -eq $Value) { return $null }
    try { return [math]::Floor(((Get-Date) - [datetime]$Value).TotalDays) } catch { return $null }
}

function Protect-Text($Value) {
    # Mascara segredos que as vezes aparecem em linha de comando de processos/tarefas.
    if ($null -eq $Value) { return $null }
    $s = [string]$Value
    $s = $s -replace '(?i)(password|passwd|pwd|token|secret|api[_-]?key|authorization)(\s*[:=]\s*)\S+', '$1$2***'
    $s = $s -replace '(?i)(-Password|-Credential|/password:)\s+\S+', '$1 ***'
    return $s
}
function Get-NZAgentReport {
    $now = Get-Date
    $stopwatch = [Diagnostics.Stopwatch]::StartNew()
    $quick = ($Profile -eq 'Quick')
    $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

    # ---------- Sistema e hardware ----------
    $os = Get-CimInstance Win32_OperatingSystem
    $cs = Get-CimInstance Win32_ComputerSystem
    $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
    $bios = Get-CimInstance Win32_BIOS | Select-Object -First 1
    $disks = @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' | ForEach-Object {
        $freePct = if ($_.Size -gt 0) { [math]::Round(100 * $_.FreeSpace / $_.Size, 1) } else { $null }
        [pscustomobject]@{ Drive = $_.DeviceID; Label = $_.VolumeName
            SizeGB = [math]::Round($_.Size / 1GB, 1); FreeGB = [math]::Round($_.FreeSpace / 1GB, 1); FreePercent = $freePct }
    })
    foreach ($d in $disks) {
        if ($null -ne $d.FreePercent -and $d.FreePercent -lt 5) {
            Add-Finding 'Alto' 'Sistema' 'DISK_ALMOST_FULL' "Disco $($d.Drive) quase cheio" "Restam apenas $($d.FreeGB) GB livres ($($d.FreePercent)%). Disco cheio trava atualizações e pode corromper dados." 'Libere espaço: esvazie a Lixeira, desinstale programas sem uso e mova arquivos grandes para outro disco ou nuvem.'
        } elseif ($null -ne $d.FreePercent -and $d.FreePercent -lt 10) {
            Add-Finding 'Medio' 'Sistema' 'DISK_LOW_SPACE' "Pouco espaço livre no disco $($d.Drive)" "Restam $($d.FreeGB) GB livres ($($d.FreePercent)%)." 'Planeje liberar espaço para o Windows conseguir atualizar sem erro.'
        }
    }
    $uptimeDays = Days-Since $os.LastBootUpTime
    if ($null -ne $uptimeDays -and $uptimeDays -ge 30) {
        Add-Finding 'Baixo' 'Sistema' 'LONG_UPTIME' 'Computador ligado há muito tempo sem reiniciar' "Última inicialização ha $uptimeDays dias. Atualizações de segurança muitas vezes so valem depois de reiniciar." 'Reinicie o computador e confira se ha atualizações pendentes.'
    }

    # ---------- Antivírus / Defender ----------
    $def = $null
    try { $def = Get-MpComputerStatus -ErrorAction Stop } catch { Add-NotChecked 'Estado do Microsoft Defender (cmdlet indisponível ou sem permissão)' }
    $avProducts = @()
    try {
        $avProducts = @(Get-CimInstance -Namespace 'root\SecurityCenter2' -ClassName AntiVirusProduct -ErrorAction Stop |
            Select-Object displayName, productState, pathToSignedProductExe)
    } catch { Add-NotChecked 'Lista de antivírus do Centro de Segurança do Windows' }
    $otherAv = @($avProducts | Where-Object { $_.displayName -notmatch 'Defender|Windows Security' })

    if ($def) {
        if (-not $def.AntivirusEnabled -and $otherAv.Count -eq 0) {
            Add-Finding 'Critico' 'Antivírus' 'NO_ANTIVIRUS' 'Antivírus desativado' 'O Microsoft Defender informa que o antivírus está desligado e nenhum outro antivírus foi localizado.' 'Ative o antivírus imediatamente em Segurança do Windows > Proteção contra vírus e ameaças.'
        } elseif (-not $def.AntivirusEnabled -and $otherAv.Count -gt 0) {
            Add-Finding 'Info' 'Antivírus' 'OTHER_AV_ACTIVE' 'Outro antivírus instalado' ("Defender desligado, mas ha outro antivírus: " + (($otherAv | ForEach-Object { $_.displayName }) -join ', ') + '. Isso e normal quando um antivírus de terceiros assume a proteção.') 'Confirme no programa do antivírus se a proteção em tempo real esta ativa e atualizada.'
        }
        if ($def.AntivirusEnabled -and -not $def.RealTimeProtectionEnabled) {
            Add-Finding 'Critico' 'Antivírus' 'REALTIME_OFF' 'Proteção em tempo real desligada' 'Arquivos novos não estão sendo verificados ao serem abertos.' 'Reative a proteção em tempo real em Segurança do Windows.'
        }
        if ($def.AntivirusEnabled -and $def.PSObject.Properties['IsTamperProtected'] -and -not $def.IsTamperProtected) {
            Add-Finding 'Alto' 'Antivírus' 'TAMPER_PROTECTION_OFF' 'Proteção contra adulteração desligada' 'Sem ela, um programa malicioso pode desligar o Defender sozinho.' 'Ative em Segurança do Windows > Proteção contra vírus e ameaças > Configurações de proteção.'
        }
        if ($def.AntivirusEnabled -and -not $def.BehaviorMonitorEnabled) {
            Add-Finding 'Medio' 'Antivírus' 'BEHAVIOR_MONITOR_OFF' 'Monitoramento de comportamento desligado' 'O Defender não está observando comportamento suspeito de programas.' 'Reative nas configurações de proteção contra vírus e ameaças.'
        }
        $sigAge = Days-Since $def.AntivirusSignatureLastUpdated
        if ($def.AntivirusEnabled -and $null -ne $sigAge -and $sigAge -gt 14) {
            Add-Finding 'Alto' 'Antivírus' 'SIGNATURES_OLD' 'Assinaturas do antivírus muito antigas' "Última atualização há $sigAge dias. Ameaças novas podem não ser reconhecidas." 'Abra o Windows Update e instale as atualizações de inteligência de segurança.'
        } elseif ($def.AntivirusEnabled -and $null -ne $sigAge -and $sigAge -gt 7) {
            Add-Finding 'Medio' 'Antivírus' 'SIGNATURES_AGING' 'Assinaturas do antivírus desatualizadas' "Última atualização há $sigAge dias." 'Atualize pelo Windows Update.'
        }
        $scanAge = Days-Since $def.QuickScanEndTime
        if ($def.AntivirusEnabled -and ($null -eq $scanAge -or $scanAge -gt 30)) {
            $txt = if ($null -eq $scanAge) { 'Não há registro de verificação rápida concluída.' } else { "Última verificação rápida há $scanAge dias." }
            Add-Finding 'Medio' 'Antivírus' 'NO_RECENT_SCAN' 'Sem verificação recente do antivírus' $txt 'Faça uma verificação completa em Segurança do Windows > Opções de verificação.'
        }
    }

    # ---------- Firewall ----------
    $fw = @()
    try { $fw = @(Get-NetFirewallProfile -ErrorAction Stop | Select-Object Name, Enabled, DefaultInboundAction, DefaultOutboundAction) }
    catch { Add-NotChecked 'Perfis do Firewall do Windows' }
    foreach ($p in $fw) {
        if (-not $p.Enabled) {
            Add-Finding 'Alto' 'Firewall' 'FIREWALL_OFF' "Firewall desligado no perfil $($p.Name)" 'Conexões de entrada não estão sendo filtradas nesse perfil de rede.' 'Ative o firewall em Segurança do Windows > Firewall e proteção de rede.'
        }
    }
    $fwAllowRules = $null
    try { if (-not $quick) { $fwAllowRules = @(Get-NetFirewallRule -Enabled True -Direction Inbound -Action Allow -ErrorAction Stop).Count } } catch { }

    # ---------- Atualizações ----------
    $hotfixes = @(Get-HotFix | Sort-Object InstalledOn -Descending | Select-Object -First 10 |
        ForEach-Object { [pscustomobject]@{ Id = $_.HotFixID; Description = $_.Description; InstalledOn = To-Iso $_.InstalledOn } })
    $lastHotfix = $null
    if ($hotfixes.Count -gt 0) { $lastHotfix = $hotfixes[0].InstalledOn }
    $hotfixAge = Days-Since $lastHotfix
    if ($null -ne $hotfixAge -and $hotfixAge -gt 120) {
        Add-Finding 'Alto' 'Atualizações' 'UPDATES_VERY_OLD' 'Windows sem atualização há muito tempo' "A atualização mais recente localizada é de $lastHotfix ($hotfixAge dias). Correcoes de segurança importantes podem estar faltando." 'Abra Configurações > Windows Update e instale tudo que estiver pendente.'
    } elseif ($null -ne $hotfixAge -and $hotfixAge -gt 60) {
        Add-Finding 'Medio' 'Atualizações' 'UPDATES_OLD' 'Windows possivelmente desatualizado' "A atualização mais recente localizada é de $lastHotfix ($hotfixAge dias)." 'Confira o Windows Update.'
    }
    $wuService = Get-Service -Name wuauserv -ErrorAction SilentlyContinue
    if ($wuService -and $wuService.StartType -eq 'Disabled') {
        Add-Finding 'Medio' 'Atualizações' 'WINDOWS_UPDATE_DISABLED' 'Serviço do Windows Update desativado' 'O computador não recebe correções de segurança automaticamente.' 'Reative o serviço Windows Update (tipo de inicialização Manual ou Automático).'
    }
    $pendingReboot = $false
    foreach ($k in @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending',
                     'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')) {
        if (Test-Path $k) { $pendingReboot = $true }
    }
    if ($pendingReboot) {
        Add-Finding 'Baixo' 'Atualizações' 'PENDING_REBOOT' 'Reinicializacao pendente de atualização' 'Ha atualização instalada esperando reiniciar para valer.' 'Reinicie o computador quando possível.'
    }

    # ---------- Proteções do sistema (hardening) ----------
    $uac = $null
    try { $uac = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' -Name EnableLUA -ErrorAction Stop).EnableLUA } catch { }
    if ($uac -eq 0) {
        Add-Finding 'Alto' 'Proteções' 'UAC_OFF' 'Controle de Conta de Usuário (UAC) desligado' 'Programas podem ganhar privilégio de administrador sem pedir confirmacao.' 'Reative o UAC em Painel de Controle > Contas de Usuário > Alterar configurações do UAC.'
    }
    $secureBoot = $null
    try { $secureBoot = Confirm-SecureBootUEFI -ErrorAction Stop } catch { Add-NotChecked 'Secure Boot (indisponível neste equipamento/firmware)' }
    if ($secureBoot -eq $false) {
        Add-Finding 'Medio' 'Proteções' 'SECURE_BOOT_OFF' 'Secure Boot desligado' 'A inicialização não está verificando a assinatura do carregador do sistema.' 'Ative o Secure Boot nas configurações UEFI/BIOS, se o equipamento suportar.'
    }
    $tpm = $null
    try {
        $t = Get-Tpm -ErrorAction Stop
        $tpm = [pscustomobject]@{ Present = $t.TpmPresent; Ready = $t.TpmReady; Enabled = $t.TpmEnabled; Activated = $t.TpmActivated }
    } catch { Add-NotChecked 'TPM (modulo de plataforma confiável)' }
    if ($tpm -and -not $tpm.Present) {
        Add-Finding 'Baixo' 'Proteções' 'TPM_ABSENT' 'TPM não localizado' 'Sem TPM, recursos como BitLocker com proteção de hardware e Windows Hello ficam limitados.' 'Verifique na UEFI/BIOS se o TPM (ou fTPM/PTT) esta ativado.'
    } elseif ($tpm -and $tpm.Present -and -not $tpm.Ready) {
        Add-Finding 'Baixo' 'Proteções' 'TPM_NOT_READY' 'TPM presente, mas não pronto' 'O TPM existe, porém não está pronto para uso.' 'Confira o status em Segurança do Windows > Segurança do dispositivo.'
    }
    $bitlocker = @()
    try {
        $bitlocker = @(Get-BitLockerVolume -ErrorAction Stop | ForEach-Object {
            [pscustomobject]@{ MountPoint = $_.MountPoint; VolumeStatus = [string]$_.VolumeStatus
                ProtectionStatus = [string]$_.ProtectionStatus; EncryptionPercentage = $_.EncryptionPercentage }
        })
        $sysVol = $bitlocker | Where-Object { $_.MountPoint -eq $env:SystemDrive } | Select-Object -First 1
        if ($sysVol -and $sysVol.ProtectionStatus -ne 'On') {
            Add-Finding 'Medio' 'Proteções' 'BITLOCKER_OFF' 'Disco do sistema sem criptografia (BitLocker)' 'Se o notebook for roubado ou o disco retirado, os arquivos podem ser lidos fora do Windows.' 'Ative a criptografia do dispositivo/BitLocker e guarde a chave de recuperação em local seguro.'
        }
    } catch { Add-NotChecked 'BitLocker (edição do Windows ou permissão insuficiente)' }

    $lsaPpl = $null
    try { $lsaPpl = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa' -Name RunAsPPL -ErrorAction Stop).RunAsPPL } catch { }
    if ($null -eq $lsaPpl -or $lsaPpl -eq 0) {
        Add-Finding 'Baixo' 'Proteções' 'LSA_PROTECTION_OFF' 'Proteção LSA não ativada' 'Sem ela, e mais fácil roubar senhas da memória em ataques avancados.' 'Ative em Segurança do Windows > Segurança do dispositivo > Isolamento de núcleo, quando disponível.'
    }
    $smb1 = $null
    try {
        $s = Get-SmbServerConfiguration -ErrorAction Stop
        $smb1 = [bool]$s.EnableSMB1Protocol
        if ($smb1) {
            Add-Finding 'Alto' 'Rede' 'SMB1_ENABLED' 'Protocolo SMBv1 ativado' 'SMBv1 e antigo e foi a porta de entrada de ransomwares famosos (WannaCry).' 'Desative o SMBv1 nos Recursos do Windows, salvo se algum equipamento antigo depender dele.'
        }
    } catch { Add-NotChecked 'Configuracao do servidor SMB' }

    $rdpValue = $null
    try { $rdpValue = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server' -Name fDenyTSConnections -ErrorAction Stop).fDenyTSConnections } catch { }
    $rdpEnabled = ($rdpValue -eq 0)
    $rdpNla = $null
    try { $rdpNla = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp' -Name UserAuthentication -ErrorAction Stop).UserAuthentication } catch { }
    if ($rdpEnabled) {
        Add-Finding 'Medio' 'Acesso remoto' 'RDP_ENABLED' 'Área de Trabalho Remota (RDP) ativada' 'O computador aceita conexões remotas pela rede. Confirme se isso é intencional e quem pode conectar.' 'Se não usa, desative em Configurações > Sistema > Área de Trabalho Remota. Se usa, restrinja por firewall/VPN e use senhas fortes.'
        if ($rdpNla -eq 0) {
            Add-Finding 'Alto' 'Acesso remoto' 'RDP_NLA_OFF' 'RDP sem Autenticacao em Nível de Rede (NLA)' 'Sem NLA, a tela de logon fica exposta antes da autenticacao, facilitando ataques.' 'Ative a opção "Permitir conexões somente de computadores com NLA".'
        }
    }
    $remoteAssistance = $null
    try { $remoteAssistance = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Remote Assistance' -Name fAllowToGetHelp -ErrorAction Stop).fAllowToGetHelp } catch { }
    $winrmService = Get-Service -Name WinRM -ErrorAction SilentlyContinue
    if ($winrmService -and $winrmService.Status -eq 'Running') {
        Add-Finding 'Info' 'Acesso remoto' 'WINRM_RUNNING' 'Gerenciamento remoto do Windows (WinRM) em execução' 'Permite administracao remota via PowerShell para contas autorizadas. Normal em ambientes gerenciados e necessário para a auditoria remota do NZ CYBER AUDIT.' 'Confirme se o WinRM e necessário neste computador e se o firewall limita quem pode conectar.'
    }
    $autoRun = $null
    try { $autoRun = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\AutoplaySettings' -Name DisableAutoplay -ErrorAction Stop).DisableAutoplay } catch { }
    $execPolicy = [string](Get-ExecutionPolicy)

    # ---------- Contas de usuário ----------
    $users = @()
    try {
        $users = @(Get-LocalUser -ErrorAction Stop | ForEach-Object {
            [pscustomobject]@{ Name = $_.Name; Enabled = $_.Enabled; Description = $_.Description
                LastLogon = To-Iso $_.LastLogon; PasswordLastSet = To-Iso $_.PasswordLastSet
                PasswordExpires = To-Iso $_.PasswordExpires; PasswordRequired = $_.PasswordRequired }
        })
    } catch { Add-NotChecked 'Usuários locais' }
    $admins = @()
    try {
        $admins = @(Get-LocalGroupMember -Group 'Administrators' -ErrorAction Stop |
            Select-Object Name, ObjectClass, PrincipalSource)
    } catch {
        try { $admins = @(Get-LocalGroupMember -SID 'S-1-5-32-544' -ErrorAction Stop | Select-Object Name, ObjectClass, PrincipalSource) }
        catch { Add-NotChecked 'Membros do grupo Administradores' }
    }
    $enabledUsers = @($users | Where-Object { $_.Enabled })
    if ($admins.Count -gt 3) {
        Add-Finding 'Baixo' 'Contas' 'MANY_ADMINS' 'Muitas contas administradoras' ("Foram localizadas $($admins.Count) contas no grupo Administradores. Quanto mais administradores, maior o estrago se uma senha vazar.") 'Mantenha como administrador apenas quem realmente precisa; o uso diário deve ser com conta padrão.'
    }
    foreach ($u in $enabledUsers) {
        if ($u.Name -match '^(Guest|Convidado|DefaultAccount)$') {
            Add-Finding 'Medio' 'Contas' 'GUEST_ENABLED' "Conta '$($u.Name)' ativada" 'Contas de convidado ativadas facilitam acesso não identificado ao computador.' 'Desative a conta de convidado se ela não for necessária.'
        }
        if ($u.PasswordRequired -eq $false) {
            Add-Finding 'Alto' 'Contas' 'NO_PASSWORD_REQUIRED' "Conta '$($u.Name)' sem exigencia de senha" 'Essa conta pode entrar sem senha.' 'Defina uma senha forte para a conta ou desative-a.'
        }
        $pwdAge = Days-Since $u.PasswordLastSet
        if ($null -ne $pwdAge -and $pwdAge -gt 365) {
            Add-Finding 'Baixo' 'Contas' 'OLD_PASSWORD' "Senha da conta '$($u.Name)' muito antiga" "A senha não e trocada há $pwdAge dias." 'Troque a senha e ative a verificação em duas etapas onde for possível (conta Microsoft/Google).'
        }
    }

    # ---------- Rede ----------
    $adapters = @()
    try {
        $adapters = @(Get-NetIPConfiguration -ErrorAction Stop | Where-Object { $_.IPv4Address } | ForEach-Object {
            [pscustomobject]@{ Interface = $_.InterfaceAlias
                IPv4 = (@($_.IPv4Address | ForEach-Object { $_.IPAddress }) -join ', ')
                Gateway = (@($_.IPv4DefaultGateway | ForEach-Object { $_.NextHop }) -join ', ')
                DnsServers = (@($_.DNSServer.ServerAddresses) -join ', ') }
        })
    } catch { Add-NotChecked 'Adaptadores de rede (IP, gateway e DNS)' }
    $netProfiles = @()
    try { $netProfiles = @(Get-NetConnectionProfile -ErrorAction Stop | Select-Object Name, InterfaceAlias, NetworkCategory) } catch { }
    foreach ($np in $netProfiles) {
        if ([string]$np.NetworkCategory -eq 'Public') {
            Add-Finding 'Info' 'Rede' 'PUBLIC_NETWORK_PROFILE' "Rede '$($np.Name)' marcada como Pública" 'Em rede pública o Windows bloqueia mais conexões de entrada, o que e bom fora de casa/empresa. Compartilhamentos podem não funcionar nesse perfil.' 'Em casa ou na empresa, se precisar compartilhar impressora/pastas, mude para Privada apenas em rede confiável.'
        }
    }

    $procById = @{}
    $processes = @(Get-CimInstance Win32_Process | ForEach-Object {
        $procById[[int]$_.ProcessId] = $_.Name
        [pscustomobject]@{ ProcessId = $_.ProcessId; ParentProcessId = $_.ParentProcessId; Name = $_.Name
            ExecutablePath = $_.ExecutablePath; CommandLine = if ($quick) { $null } else { Protect-Text $_.CommandLine } }
    })
    $listening = @()
    try {
        $listening = @(Get-NetTCPConnection -State Listen -ErrorAction Stop | Sort-Object LocalPort, LocalAddress | ForEach-Object {
            [pscustomobject]@{ LocalAddress = $_.LocalAddress; LocalPort = $_.LocalPort
                PID = $_.OwningProcess; Process = $procById[[int]$_.OwningProcess] }
        })
    } catch { Add-NotChecked 'Portas TCP em escuta' }
    $riskyPorts = @{ 21 = 'FTP (senha sem criptografia)'; 23 = 'Telnet (sem criptografia)'; 5900 = 'VNC (acesso remoto a tela)'; 3306 = 'MySQL exposto'; 1433 = 'SQL Server exposto'; 6379 = 'Redis exposto'; 27017 = 'MongoDB exposto' }
    foreach ($l in $listening) {
        if ($riskyPorts.ContainsKey([int]$l.LocalPort) -and $l.LocalAddress -notin @('127.0.0.1', '::1')) {
            $sev = if ([int]$l.LocalPort -in @(23, 6379, 27017)) { 'Alto' } else { 'Medio' }
            Add-Finding $sev 'Rede' 'RISKY_LISTENING_PORT' "Porta $($l.LocalPort) aberta para a rede ($($riskyPorts[[int]$l.LocalPort]))" "Processo: $($l.Process) (PID $($l.PID)), escutando em $($l.LocalAddress)." 'Confirme se esse serviço precisa ficar acessível na rede. Se não precisar, feche o programa ou bloqueie no firewall.'
        }
    }
    $connections = @()
    try {
        $connections = @(Get-NetTCPConnection -State Established -ErrorAction Stop | ForEach-Object {
            [pscustomobject]@{ LocalAddress = $_.LocalAddress; LocalPort = $_.LocalPort
                RemoteAddress = $_.RemoteAddress; RemotePort = $_.RemotePort
                PID = $_.OwningProcess; Process = $procById[[int]$_.OwningProcess] }
        })
    } catch { Add-NotChecked 'Conexões TCP estabelecidas' }

    $shares = @()
    try {
        $shares = @(Get-SmbShare -ErrorAction Stop | Where-Object { $_.Name -notmatch '^(ADMIN\$|C\$|D\$|E\$|IPC\$|print\$)$' } |
            Select-Object Name, Path, Description)
        foreach ($sh in $shares) {
            Add-Finding 'Info' 'Rede' 'SMB_SHARE' "Pasta compartilhada na rede: $($sh.Name)" "Caminho: $($sh.Path). Quem tiver permissão na rede pode acessar esses arquivos." 'Revise as permissões da pasta e compartilhe apenas com quem precisa.'
        }
    } catch { Add-NotChecked 'Compartilhamentos de pasta (SMB)' }

    # ---------- Programas instalados e acesso remoto ----------
    $software = @(Get-ItemProperty 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*' |
        Where-Object { $_.DisplayName } |
        ForEach-Object { [pscustomobject]@{ DisplayName = $_.DisplayName; DisplayVersion = $_.DisplayVersion
            Publisher = $_.Publisher; InstallDate = $_.InstallDate } } |
        Sort-Object DisplayName -Unique)
    $remoteNames = 'AnyDesk|TeamViewer|RustDesk|UltraViewer|Supremo|VNC|Remote Utilities|Chrome Remote Desktop|ScreenConnect|ConnectWise|Atera|Splashtop|Ammyy|LogMeIn|GoToMyPC|Parsec'
    $remoteApps = @($software | Where-Object { $_.DisplayName -match $remoteNames })
    foreach ($app in $remoteApps) {
        Add-Finding 'Info' 'Acesso remoto' 'REMOTE_TOOL_INSTALLED' "Programa de acesso remoto instalado: $($app.DisplayName)" 'Isso não e problema por si so, mas e a ferramenta preferida de golpistas que fingem ser do banco/suporte. Confirme que foi você ou sua empresa que instalou.' 'Se não reconhecer, desinstale. Se usa, mantenha atualizado, com senha forte e verificação em duas etapas.'
    }

    # ---------- Inicialização, tarefas e serviços ----------
    $startup = @(Get-CimInstance Win32_StartupCommand | ForEach-Object {
        [pscustomobject]@{ Name = $_.Name; Command = Protect-Text $_.Command; Location = $_.Location; User = $_.User } })
    foreach ($st in $startup) {
        if ($st.Command -match '\\(Temp|Downloads|AppData\\Local\\Temp)\\') {
            Add-Finding 'Medio' 'Inicialização' 'STARTUP_FROM_TEMP' "Programa inicia com o Windows a partir de pasta temporária: $($st.Name)" "Comando: $($st.Command). Programas legítimos raramente iniciam de Temp/Downloads." 'Investigue a origem; se não reconhecer, desative em Gerenciador de Tarefas > Aplicativos de inicialização e faça uma verificação completa do antivírus.'
        }
    }
    $tasks = @()
    try {
        $tasks = @(Get-ScheduledTask -ErrorAction Stop | Where-Object { $_.State -ne 'Disabled' -and $_.TaskPath -notmatch '^\\Microsoft\\' } |
            ForEach-Object { [pscustomobject]@{ TaskName = $_.TaskName; TaskPath = $_.TaskPath; State = [string]$_.State
                Actions = Protect-Text (($_.Actions | ForEach-Object { ($_.Execute + ' ' + $_.Arguments).Trim() }) -join '; ') } })
        foreach ($t in $tasks) {
            if ($t.Actions -match '\\(Temp|Downloads)\\|powershell.*(-enc|-EncodedCommand)|mshta|wscript.*http|cscript.*http') {
                Add-Finding 'Medio' 'Inicialização' 'SUSPICIOUS_TASK' "Tarefa agendada para revisar: $($t.TaskName)" "Acao: $($t.Actions). Tarefas com comandos codificados ou vindos de pastas temporárias merecem conferência." 'Se não reconhecer a tarefa, desative-a no Agendador de Tarefas e faça uma verificação completa do antivírus.'
            }
        }
    } catch { Add-NotChecked 'Tarefas agendadas' }
    $services = @(Get-CimInstance Win32_Service | Where-Object { $_.State -eq 'Running' } | ForEach-Object {
        [pscustomobject]@{ Name = $_.Name; DisplayName = $_.DisplayName; StartMode = $_.StartMode
            StartName = $_.StartName; PathName = Protect-Text $_.PathName } })
    foreach ($svc in $services) {
        if ($svc.PathName -match '\\(Temp|Downloads)\\') {
            Add-Finding 'Medio' 'Serviços' 'SERVICE_FROM_TEMP' "Serviço rodando a partir de pasta temporária: $($svc.DisplayName)" "Caminho: $($svc.PathName)." 'Investigue a origem do serviço; se não reconhecer, pare-o e faça uma verificação completa do antivírus.'
        }
    }
    $suspiciousProcs = @($processes | Where-Object { $_.ExecutablePath -match '\\(Temp|Downloads)\\' })
    foreach ($pr in $suspiciousProcs) {
        Add-Finding 'Baixo' 'Processos' 'PROCESS_FROM_TEMP' "Programa rodando a partir de pasta temporária: $($pr.Name)" "Caminho: $($pr.ExecutablePath) (PID $($pr.ProcessId)). Pode ser instalador legítimo, mas vale conferir." 'Se não estiver instalando nada agora, feche o programa e faça uma verificação do antivírus.'
    }

    # ---------- Eventos recentes (7 dias) ----------
    $events = [ordered]@{ FailedLogons7d = $null; RemoteLogons7d = $null; NewServices7d = $null
        DefenderDetections7d = $null; AccountsCreated7d = $null; Note = 'Contagens dos últimos 7 dias; exigem privilégio de administrador.' }
    $since = $now.AddDays(-7)
    if ($quick) { Add-NotChecked 'Eventos recentes de logon/Defender (modo rápido; use o modo completo para conferir)' }
    if (-not $quick) { try {
        $events['FailedLogons7d'] = @(Get-WinEvent -FilterHashtable @{ LogName = 'Security'; Id = 4625; StartTime = $since } -ErrorAction Stop).Count
    } catch { if ($_.Exception.Message -match 'No events were found|Nenhum evento') { $events['FailedLogons7d'] = 0 } else { Add-NotChecked 'Tentativas de logon que falharam (registro de segurança)' } }
    try {
        $events['RemoteLogons7d'] = @(Get-WinEvent -FilterHashtable @{ LogName = 'Security'; Id = 4624; StartTime = $since } -ErrorAction Stop |
            Where-Object { $_.Message -match 'Logon Type:\s+10|Tipo de Logon:\s+10' }).Count
    } catch { if ($_.Exception.Message -match 'No events were found|Nenhum evento') { $events['RemoteLogons7d'] = 0 } }
    try {
        $events['NewServices7d'] = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 7045; StartTime = $since } -ErrorAction Stop).Count
    } catch { if ($_.Exception.Message -match 'No events were found|Nenhum evento') { $events['NewServices7d'] = 0 } }
    try {
        $events['DefenderDetections7d'] = @(Get-WinEvent -FilterHashtable @{ LogName = 'Microsoft-Windows-Windows Defender/Operational'; Id = 1116; StartTime = $since } -ErrorAction Stop).Count
    } catch { if ($_.Exception.Message -match 'No events were found|Nenhum evento') { $events['DefenderDetections7d'] = 0 } }
    try {
        $events['AccountsCreated7d'] = @(Get-WinEvent -FilterHashtable @{ LogName = 'Security'; Id = 4720; StartTime = $since } -ErrorAction Stop).Count
    } catch { if ($_.Exception.Message -match 'No events were found|Nenhum evento') { $events['AccountsCreated7d'] = 0 } }
    }
    if ($null -ne $events.FailedLogons7d -and $events.FailedLogons7d -gt 100) {
        Add-Finding 'Alto' 'Contas' 'MANY_FAILED_LOGONS' 'Muitas tentativas de logon que falharam' "$($events.FailedLogons7d) falhas nos últimos 7 dias. Pode ser ataque de adivinhação de senha, principalmente se o RDP estiver exposto." 'Confira se o RDP está acessível da internet, troque senhas fracas e considere bloquear tentativas repetidas (política de bloqueio de conta).'
    } elseif ($null -ne $events.FailedLogons7d -and $events.FailedLogons7d -gt 20) {
        Add-Finding 'Medio' 'Contas' 'FAILED_LOGONS' 'Tentativas de logon que falharam acima do normal' "$($events.FailedLogons7d) falhas nos últimos 7 dias." 'Confira se alguém está errando a senha ou se há tentativas de acesso não autorizado.'
    }
    if ($null -ne $events.DefenderDetections7d -and $events.DefenderDetections7d -gt 0) {
        Add-Finding 'Medio' 'Antivírus' 'DEFENDER_DETECTIONS' 'O antivírus detectou ameaças recentemente' "$($events.DefenderDetections7d) detecção(ões) nos últimos 7 dias." 'Veja o histórico em Segurança do Windows > Proteção contra vírus e ameaças e confirme que tudo foi removido/quarentenado.'
    }
    if ($null -ne $events.AccountsCreated7d -and $events.AccountsCreated7d -gt 0) {
        Add-Finding 'Info' 'Contas' 'ACCOUNTS_CREATED' 'Conta de usuário criada recentemente' "$($events.AccountsCreated7d) conta(s) criada(s) nos últimos 7 dias." 'Confirme que a criação foi autorizada.'
    }

    # ---------- Certificados ----------
    $certsExpiring = @()
    if ($quick) { Add-NotChecked 'Certificados do computador (modo rápido)' }
    if (-not $quick) { try {
        $certsExpiring = @(Get-ChildItem Cert:\LocalMachine\My -ErrorAction Stop |
            Where-Object { $_.NotAfter -lt $now.AddDays(30) } |
            ForEach-Object { [pscustomobject]@{ Subject = $_.Subject; NotAfter = To-Iso $_.NotAfter; Expired = ($_.NotAfter -lt $now) } })
        foreach ($c in $certsExpiring) {
            if ($c.Expired) {
                Add-Finding 'Baixo' 'Certificados' 'CERT_EXPIRED' 'Certificado digital vencido' "$($c.Subject) venceu em $($c.NotAfter)." 'Renove o certificado se ele ainda for usado (e-CNPJ, nota fiscal etc.).'
            }
        }
    } catch { Add-NotChecked 'Certificados do computador' } }

    # ---------- Verificações adicionais (5.3): persistência, adulteração e suporte do sistema ----------
    $hardening = [ordered]@{}

    # Fim de suporte do Windows
    try {
        $build = [int]$os.BuildNumber
        if ($os.Caption -notmatch 'Server') {
            if ($build -lt 22000) {
                $hardening['OsSupport'] = 'Windows 10 (suporte encerrado em 14/10/2025)'
                Add-Finding 'Alto' 'Sistema' 'OS_END_OF_SUPPORT' 'Windows 10 sem suporte de segurança' "Este computador roda $($os.Caption) (build $build). O suporte gratuito do Windows 10 terminou em 14/10/2025; sem o programa ESU, novas falhas não são corrigidas." 'Atualize para o Windows 11 se o equipamento permitir; caso contrário, contrate o ESU ou planeje a troca do equipamento e isole-o da internet enquanto isso.'
            } elseif ($build -le 22631) {
                $hardening['OsSupport'] = "Windows 11 build $build (versão antiga)"
                Add-Finding 'Medio' 'Sistema' 'OS_VERSION_OLD' 'Versão do Windows 11 antiga, sem atualizações de segurança' "Build $build (21H2/22H2/23H2). Essas versões já saíram do período de suporte." 'Atualize para a versão mais recente do Windows 11 em Configurações > Windows Update.'
            } else { $hardening['OsSupport'] = 'Em suporte (conferir edição)' }
        }
    } catch { Add-NotChecked 'Situação de suporte do Windows' }

    # Exclusões do Defender (técnica comum para esconder malware)
    try {
        $mp = Get-MpPreference -ErrorAction Stop
        $exPaths = @($mp.ExclusionPath | Where-Object { $_ -and $_ -notmatch 'N/A' })
        $exExt = @($mp.ExclusionExtension | Where-Object { $_ -and $_ -notmatch 'N/A' })
        $exProc = @($mp.ExclusionProcess | Where-Object { $_ -and $_ -notmatch 'N/A' })
        $hardening['DefenderExclusions'] = [pscustomobject]@{ Paths = $exPaths; Extensions = $exExt; Processes = $exProc }
        $broad = @($exPaths | Where-Object { $_ -match '^[A-Za-z]:\\?$|^[A-Za-z]:\\Users\\?$|\\Temp\\?$|\\Downloads\\?$|\\AppData\\?|\\ProgramData\\?$|^[A-Za-z]:\\Windows\\?$' })
        $riskyExt = @($exExt | Where-Object { $_.TrimStart('.') -match '^(exe|dll|ps1|bat|cmd|vbs|js|scr|msi)$' })
        if ($broad.Count -gt 0 -or $riskyExt.Count -gt 0) {
            Add-Finding 'Alto' 'Antivírus' 'DEFENDER_EXCLUSION_BROAD' 'Antivírus configurado para ignorar locais ou tipos de arquivo de risco' ("Exclusões amplas: " + ((@($broad) + @($riskyExt)) -join ', ') + '. Malware costuma criar exclusões assim para não ser detectado.') 'Abra Segurança do Windows > Proteção contra vírus > Gerenciar configurações > Exclusões e remova o que você não reconhece. Em seguida, faça uma verificação completa.'
        } elseif (($exPaths.Count + $exExt.Count + $exProc.Count) -gt 0) {
            Add-Finding 'Baixo' 'Antivírus' 'DEFENDER_EXCLUSIONS' 'Antivírus com exclusões configuradas' ("$($exPaths.Count) pasta(s)/arquivo(s), $($exExt.Count) extensão(ões), $($exProc.Count) processo(s). Exemplos: " + ((@($exPaths) + @($exExt) + @($exProc) | Select-Object -First 5) -join ', ')) 'Confirme que cada exclusão foi pedida por um programa legítimo (jogos, bancos de dados, sistemas fiscais) e remova as demais.'
        }
    } catch { Add-NotChecked 'Exclusões do antivírus' }

    # Logon automático e credenciais fracas de sessão
    try {
        $wl = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon' -ErrorAction Stop
        if ("$($wl.AutoAdminLogon)" -eq '1') {
            if ($wl.DefaultPassword) {
                Add-Finding 'Alto' 'Contas' 'AUTOLOGON_PASSWORD' 'Senha de logon automático gravada em texto no registro' "O Windows entra sozinho na conta '$($wl.DefaultUserName)' e a senha está legível no registro (o valor não é copiado para o relatório)." 'Desative o logon automático (netplwiz) e troque a senha dessa conta.'
            } else {
                Add-Finding 'Baixo' 'Contas' 'AUTOLOGON' 'Logon automático ativado' "O Windows entra sozinho na conta '$($wl.DefaultUserName)' sem pedir senha." 'Desative em netplwiz se o computador estiver em local de acesso público ou for portátil.'
            }
        }
        if ($wl.Shell -and $wl.Shell.Trim() -ne 'explorer.exe') {
            Add-Finding 'Alto' 'Inicialização' 'WINLOGON_SHELL_MODIFIED' 'Programa de inicialização da sessão (Shell) foi alterado' "Winlogon\Shell = $($wl.Shell). O normal é explorer.exe; alteração é técnica de persistência de malware." 'Se não for um quiosque/PDV configurado de propósito, restaure o valor explorer.exe e faça uma verificação completa.'
        }
        if ($wl.Userinit -and $wl.Userinit -notmatch '^(?i)C:\\Windows\\system32\\userinit\.exe,?\s*$') {
            Add-Finding 'Alto' 'Inicialização' 'WINLOGON_USERINIT_MODIFIED' 'Userinit do Windows foi alterado' "Winlogon\Userinit = $($wl.Userinit). O normal é C:\Windows\system32\userinit.exe," 'Restaure o valor padrão e faça uma verificação completa do antivírus.'
        }
    } catch { }

    try {
        $wd = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\SecurityProviders\WDigest' -Name UseLogonCredential -ErrorAction Stop).UseLogonCredential
        if ($wd -eq 1) {
            Add-Finding 'Alto' 'Proteções' 'WDIGEST_ENABLED' 'Windows guardando senhas legíveis na memória (WDigest)' 'A opção UseLogonCredential=1 faz o Windows manter a senha em texto na memória, facilitando o roubo por ferramentas de ataque.' 'Defina UseLogonCredential como 0 (ou remova o valor) e reinicie. Investigue quem alterou.'
        }
    } catch { }

    # Persistência clássica: IFEO Debugger, AppInit_DLLs, WMI
    try {
        $ifeoRoot = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options'
        foreach ($k in @(Get-ChildItem $ifeoRoot -ErrorAction Stop)) {
            $dbg = (Get-ItemProperty $k.PSPath -Name Debugger -ErrorAction SilentlyContinue).Debugger
            if ($dbg) {
                Add-Finding 'Alto' 'Inicialização' 'IFEO_DEBUGGER' "Programa '$($k.PSChildName)' redirecionado por 'Debugger'" "Debugger = $dbg. Esse recurso é usado por malware para executar outro programa no lugar do original (ex.: sethc.exe, utilman.exe)." 'Se não foi configurado por um desenvolvedor, remova o valor Debugger e faça uma verificação completa.'
            }
        }
    } catch { }
    try {
        $appInit = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Windows' -Name AppInit_DLLs -ErrorAction Stop).AppInit_DLLs
        if ($appInit -and $appInit.Trim()) {
            Add-Finding 'Alto' 'Inicialização' 'APPINIT_DLLS' 'DLL carregada em todos os programas (AppInit_DLLs)' "Valor: $appInit. Recurso antigo muito usado por malware para se injetar em programas." 'Confirme a origem da DLL; se não reconhecer, limpe o valor e faça uma verificação completa.'
        }
    } catch { }
    if ($isAdmin) {
        try {
            $wmi = @(Get-CimInstance -Namespace 'root\subscription' -ClassName '__EventConsumer' -ErrorAction Stop |
                Where-Object { $_.CimClass.CimClassName -in @('CommandLineEventConsumer','ActiveScriptEventConsumer') })
            foreach ($c in $wmi) {
                Add-Finding 'Alto' 'Inicialização' 'WMI_PERSISTENCE' "Assinatura WMI executando comando/script: $($c.Name)" "Tipo: $($c.CimClass.CimClassName). Raramente usada em PCs comuns e muito usada por malware sem arquivo." 'Investigue a origem; se não reconhecer, remova a assinatura e faça uma verificação completa.'
            }
        } catch { Add-NotChecked 'Assinaturas WMI' }
    } else { Add-NotChecked 'Assinaturas WMI (exige Administrador)' }

    # Arquivo hosts: redirecionamento de sites (golpes bancários) ou bloqueio de antivírus
    try {
        $hostsFile = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
        $watch = 'microsoft|windowsupdate|defender|kaspersky|avast|avg|eset|malwarebytes|bitdefender|norton|mcafee|google|bradesco|itau|caixa\.gov|bb\.com|nubank|santander|sicredi|sicoob|inter\.co|mercadopago|pagseguro'
        $redir = @(); $block = @()
        foreach ($ln in @(Get-Content -LiteralPath $hostsFile -ErrorAction Stop)) {
            $t = $ln.Trim()
            if (-not $t -or $t.StartsWith('#')) { continue }
            $parts = $t -split '\s+'
            if ($parts.Count -lt 2) { continue }
            $ip = $parts[0]; $names = ($parts[1..($parts.Count - 1)] | Where-Object { $_ -notmatch '^#' }) -join ' '
            if ($names -match '^(localhost|broadcasthost|ip6-.*)$') { continue }
            if ($names -match $watch) {
                if ($ip -in @('127.0.0.1', '0.0.0.0', '::1')) { $block += $names } else { $redir += "$ip $names" }
            }
        }
        $hardening['HostsSuspiciousEntries'] = @($redir + $block).Count
        if ($redir.Count -gt 0) {
            Add-Finding 'Alto' 'Rede' 'HOSTS_REDIRECT' 'Arquivo hosts redireciona site de banco/serviço conhecido' ("Entradas: " + (($redir | Select-Object -First 5) -join '; ')) 'Abra o arquivo hosts como Administrador, remova as linhas que você não criou e troque as senhas dos serviços afetados. Isso é típico de golpe de falsa página de banco.'
        }
        if ($block.Count -gt 0) {
            Add-Finding 'Medio' 'Rede' 'HOSTS_BLOCKS_SECURITY' 'Arquivo hosts bloqueia site de atualização/antivírus/banco' ("Bloqueados: " + (($block | Select-Object -First 5) -join '; ')) 'Remova as linhas que você não criou; malware bloqueia sites de antivírus e de atualização para não ser removido.'
        }
    } catch { }

    # Proxy e DNS alterados (desvio de tráfego)
    try {
        $inet = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -ErrorAction Stop
        $proxyOn = ($inet.ProxyEnable -eq 1 -and $inet.ProxyServer)
        $pac = $inet.AutoConfigURL
        $hardening['Proxy'] = [pscustomobject]@{ Enabled = [bool]$proxyOn; Server = $inet.ProxyServer; AutoConfigUrl = $pac }
        if ($proxyOn -or $pac) {
            Add-Finding 'Medio' 'Rede' 'PROXY_CONFIGURED' 'Navegação passando por proxy ou script de configuração' ("Proxy: $($inet.ProxyServer) $pac. Comum em empresas, mas também usado por malware para interceptar acessos a bancos.") 'Se este computador não é de empresa com proxy, desative em Configurações > Rede > Proxy e verifique o antivírus.'
        }
    } catch { }
    try {
        $known = @('8.8.8.8','8.8.4.4','1.1.1.1','1.0.0.1','9.9.9.9','149.112.112.112','208.67.222.222','208.67.220.220')
        $odd = @()
        foreach ($d in @(Get-DnsClientServerAddress -AddressFamily IPv4 -ErrorAction Stop)) {
            foreach ($a in @($d.ServerAddresses)) {
                if ($a -match '^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.|169\.254\.|127\.)' -or $a -in $known) { continue }
                $odd += "$($d.InterfaceAlias): $a"
            }
        }
        $hardening['DnsNonStandard'] = @($odd | Select-Object -Unique)
        if ($odd.Count -gt 0) {
            Add-Finding 'Info' 'Rede' 'DNS_NON_STANDARD' 'DNS fora dos servidores conhecidos' ("Servidores: " + (($odd | Select-Object -Unique) -join ', ') + '. Normal quando é o DNS do provedor de internet; suspeito se você não o configurou.') 'Compare com o DNS do seu provedor. Se não reconhecer, volte para automático ou use 1.1.1.1 / 8.8.8.8 e confira o roteador.'
        }
    } catch { }

    # Serviços e recursos legados
    $rr = Get-Service -Name RemoteRegistry -ErrorAction SilentlyContinue
    if ($rr -and $rr.Status -eq 'Running') {
        Add-Finding 'Baixo' 'Acesso remoto' 'REMOTE_REGISTRY_RUNNING' 'Registro remoto do Windows em execução' 'Permite ler/alterar o registro pela rede com credenciais de administrador. Raramente necessário em PCs comuns.' 'Desative o serviço Registro Remoto se nenhuma ferramenta da empresa depender dele.'
    }
    if (-not $quick -and $isAdmin) {
        try {
            $ps2 = Get-WindowsOptionalFeature -Online -FeatureName MicrosoftWindowsPowerShellV2Root -ErrorAction Stop
            if ($ps2.State -eq 'Enabled') {
                Add-Finding 'Baixo' 'Proteções' 'POWERSHELL_V2_ENABLED' 'PowerShell 2.0 ativado' 'Versão antiga sem os registros e proteções modernos; atacantes a usam para fugir da detecção.' 'Desative em Recursos do Windows > Windows PowerShell 2.0, se nenhum sistema antigo depender dele.'
            }
        } catch { }
    }

    $cloneForensics = $null
    try {
        $cloneForensics = Get-NZFingerprint -SoftwareNames @($software | ForEach-Object { $_.DisplayName }) -IncludeArtifacts (-not $quick)
        foreach ($nc in $cloneForensics.NotChecked) { Add-NotChecked "Clonagem: $nc" }
        $art = $cloneForensics.Artifacts
        if ($art.ImageState -and $art.ImageState -ne 'IMAGE_STATE_COMPLETE') {
            Add-Finding 'Medio' 'Clonagem' 'SYSPREP_INCOMPLETE' 'Estado de imagem do Windows incompleto (sysprep)' "ImageState = $($art.ImageState). Isso aparece em imagem clonada/generalizada que não concluiu a preparação, ou instalação interrompida." 'Confirme a origem da instalação. Se o PC veio de imagem clonada, o ideal é reinstalar ou generalizar corretamente (sysprep) para gerar identidade nova.'
        }
        foreach ($tool in @($art.CloneTools)) {
            Add-Finding 'Info' 'Clonagem' 'CLONE_TOOL_PRESENT' "Ferramenta de clonagem/backup de disco instalada: $tool" 'Ter a ferramenta não prova clonagem; ela é comum em manutenção legítima. Vale confirmar se o uso foi autorizado.' 'Se não reconhecer, investigue quem instalou e quando. Guarde a impressão digital deste PC na aba Clonagem para comparar depois.'
        }
        if ($null -ne $art.EventLogCleared90d -and $art.EventLogCleared90d -gt 0) {
            Add-Finding 'Medio' 'Clonagem' 'EVENT_LOG_CLEARED' 'Registro de segurança foi limpo recentemente' "O log de segurança foi apagado $($art.EventLogCleared90d) vez(es) nos últimos 90 dias. Limpar o log apaga rastros de logon e de clonagem/manutenção." 'Pergunte quem limpou e por quê. Em trabalho sério, preserve os logs e registre a manutenção na ordem de serviço.'
        }
        if ($null -ne $art.ActivationStatus -and $art.ActivationStatus -ne 1) {
            Add-Finding 'Baixo' 'Clonagem' 'WINDOWS_NOT_ACTIVATED' 'Windows não aparece como ativado' "Estado de ativação = $($art.ActivationStatus) (1 = ativado). Troca de disco/placa ou imagem clonada pode derrubar a ativação." 'Confira Configurações > Sistema > Ativação e a licença do equipamento.'
        }
    } catch { Add-NotChecked 'Impressão digital anti-clonagem' }
    if ($script:NotChecked.Count -gt 0) {
        Add-Finding 'Info' 'Geral' 'CHECKS_SKIPPED' 'Algumas verificações não puderam ser feitas' ("Itens não verificados nesta execução: " + (($script:NotChecked | Select-Object -Unique) -join '; ') + '. A nota considera apenas o que foi verificado.') 'Execute como Administrador para a verificação completa.'
    }

    # ---------- Nota de segurança ----------
    $weights = @{ Critico = 25; Alto = 15; Medio = 8; Baixo = 3; Info = 0 }
    $deduction = 0
    foreach ($f in $script:Findings) { $deduction += $weights[$f.Severity] }
    $score = [math]::Max(0, 100 - $deduction)
    $grade = if ($score -ge 90) { 'Excelente' } elseif ($score -ge 75) { 'Bom' } elseif ($score -ge 55) { 'Atenção' } elseif ($score -ge 35) { 'Risco' } else { 'Crítico' }
    $counts = [ordered]@{}
    foreach ($sev in @('Critico','Alto','Medio','Baixo','Info')) {
        $counts[$sev] = @($script:Findings | Where-Object { $_.Severity -eq $sev }).Count
    }
    $sevOrder = @{ Critico = 0; Alto = 1; Medio = 2; Baixo = 3; Info = 4 }
    $sortedFindings = @($script:Findings | Sort-Object { $sevOrder[$_.Severity] }, Category, Title)

    [pscustomobject]@{
        Schema = 'NZCA-5.3'; Tool = 'NZ CYBER AUDIT 5.3 PRO'; Profile = $Profile
        DurationSeconds = [math]::Round($stopwatch.Elapsed.TotalSeconds, 1)
        CollectedAt = $now.ToString('yyyy-MM-dd HH:mm:ss')
        ComputerName = $env:COMPUTERNAME; Domain = $cs.Domain; User = $env:USERNAME; IsAdmin = $isAdmin
        Manufacturer = $cs.Manufacturer; Model = $cs.Model
        Score = $score; Grade = $grade; FindingCounts = [pscustomobject]$counts
        OS = [pscustomobject]@{ Caption = $os.Caption; Version = $os.Version; Build = $os.BuildNumber
            Architecture = $os.OSArchitecture; InstallDate = To-Iso $os.InstallDate; LastBoot = To-Iso $os.LastBootUpTime }
        Hardening = [pscustomobject]$hardening
        Hardware = [pscustomobject]@{ Cpu = $cpu.Name; RamGB = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1)
            BiosVersion = $bios.SMBIOSBIOSVersion; Disks = $disks }
        Security = [pscustomobject]@{
            Defender = if ($def) { [pscustomobject]@{
                AntivirusEnabled = $def.AntivirusEnabled; RealTimeProtectionEnabled = $def.RealTimeProtectionEnabled
                AntispywareEnabled = $def.AntispywareEnabled; BehaviorMonitorEnabled = $def.BehaviorMonitorEnabled
                TamperProtected = $def.IsTamperProtected; SignatureLastUpdated = To-Iso $def.AntivirusSignatureLastUpdated
                QuickScanEndTime = To-Iso $def.QuickScanEndTime; FullScanEndTime = To-Iso $def.FullScanEndTime } } else { $null }
            AntivirusProducts = @($avProducts | ForEach-Object { $_.displayName })
            Firewall = $fw; FirewallInboundAllowRules = $fwAllowRules
            RemoteDesktopEnabled = $rdpEnabled; RemoteDesktopNla = ($rdpNla -eq 1)
            RemoteAssistanceEnabled = ($remoteAssistance -eq 1); WinRmRunning = [bool]($winrmService -and $winrmService.Status -eq 'Running')
            UacEnabled = ($uac -eq 1); SecureBoot = $secureBoot; Tpm = $tpm; BitLocker = $bitlocker
            Smb1Enabled = $smb1; LsaProtection = ($lsaPpl -gt 0); ExecutionPolicy = $execPolicy
            AutoplayDisabled = ($autoRun -eq 1); PendingReboot = $pendingReboot; LastHotfix = $lastHotfix; RecentHotfixes = $hotfixes
        }
        Network = [pscustomobject]@{ Adapters = $adapters; Profiles = $netProfiles
            ListeningPorts = $listening; EstablishedConnections = $connections; Shares = $shares }
        LocalAdmins = $admins; LocalUsers = $users
        Software = $software; RemoteAccessSoftware = $remoteApps
        Startup = $startup; ScheduledTasks = $tasks; RunningServices = $services
        Processes = $processes; Events = [pscustomobject]$events
        CertificatesExpiring = $certsExpiring
        CloneForensics = $cloneForensics
        Findings = $sortedFindings
        Indicators = $sortedFindings
        NotChecked = @($script:NotChecked | Select-Object -Unique)
    }
}

# ---------- Impressão digital anti-clonagem ----------
# Método: identificadores estáveis de hardware + identidade do Windows.
# Clonar o disco copia a identidade do Windows/volume, mas não copia a série
# física do disco, o UUID da placa, o TPM nem os MACs. Comparar com uma
# referência guardada (ou entre dois PCs) revela a troca/clonagem.
function Get-NZHash([string]$Value) {
    if ([string]::IsNullOrWhiteSpace($Value)) { return $null }
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($Value.Trim().ToUpperInvariant())
        return ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-', '').ToLowerInvariant()
    } finally { $sha.Dispose() }
}
function New-NZIdEntry($Value) {
    $text = if ($null -eq $Value) { '' } else { ([string]$Value).Trim().TrimEnd('\').TrimEnd('}') }
    $masked = if ($text.Length -ge 4) { '...' + $text.Substring($text.Length - 4) }
              elseif ($text) { '...' } else { '' }
    [pscustomobject]@{ Present = [bool]$text; Hash = Get-NZHash $text; Masked = $masked }
}
function Get-NZRegValue([string]$Path, [string]$Name) {
    try { return (Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction Stop).$Name } catch { return $null }
}

function Get-NZFingerprint {
    param([string[]]$SoftwareNames = @(), [bool]$IncludeArtifacts = $true)
    $notChecked = New-Object System.Collections.ArrayList
    $sysDrive = $env:SystemDrive

    $disk = $null; $volume = $null; $partitions = @()
    try { $disk = Get-Disk -ErrorAction Stop | Where-Object { $_.IsSystem -or $_.IsBoot } | Select-Object -First 1 }
    catch { [void]$notChecked.Add('Disco do sistema (Get-Disk)') }
    try { $volume = Get-Volume -DriveLetter $sysDrive.TrimEnd(':') -ErrorAction Stop }
    catch { [void]$notChecked.Add('Volume do sistema (Get-Volume)') }
    try {
        if ($disk) { $partitions = @(Get-Partition -DiskNumber $disk.Number -ErrorAction Stop) }
    } catch { [void]$notChecked.Add('Partições do disco do sistema') }
    $logical = $null
    try { $logical = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$sysDrive'" -ErrorAction Stop }
    catch { [void]$notChecked.Add('Serial do volume (Win32_LogicalDisk)') }

    $machineSid = $null
    try {
        $account = Get-CimInstance Win32_UserAccount -Filter 'LocalAccount=True' -ErrorAction Stop |
            Where-Object { $_.SID -match '^S-1-5-21-' } | Select-Object -First 1
        if ($account) { $machineSid = ($account.SID -replace '-\d+$', '') }
    } catch { [void]$notChecked.Add('SID da máquina') }

    $uuid = $null; $baseboardSerial = $null; $biosSerial = $null
    try { $uuid = (Get-CimInstance Win32_ComputerSystemProduct -ErrorAction Stop).UUID } catch { [void]$notChecked.Add('UUID do sistema') }
    try { $baseboardSerial = (Get-CimInstance Win32_BaseBoard -ErrorAction Stop | Select-Object -First 1).SerialNumber } catch { [void]$notChecked.Add('Serial da placa-mãe') }
    try { $biosSerial = (Get-CimInstance Win32_BIOS -ErrorAction Stop | Select-Object -First 1).SerialNumber } catch { [void]$notChecked.Add('Serial do BIOS/equipamento') }

    $macs = @()
    try {
        $macs = @(Get-NetAdapter -Physical -ErrorAction Stop |
            Where-Object { $_.MacAddress } | ForEach-Object { $_.MacAddress } | Sort-Object -Unique)
    } catch { [void]$notChecked.Add('Endereços MAC físicos') }

    $tpmEk = $null
    try {
        $ek = Get-TpmEndorsementKeyInfo -Hash SHA256 -ErrorAction Stop
        if ($ek) { $tpmEk = [string]($ek | Select-Object -First 1) }
        if (-not $tpmEk -or $tpmEk -match '^\s*$') { $tpmEk = $null; [void]$notChecked.Add('Hash da chave do TPM') }
    } catch { [void]$notChecked.Add('Hash da chave do TPM') }

    $osInfo = $null
    try { $osInfo = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop } catch { }
    $installDate = if ($osInfo) { To-Iso $osInfo.InstallDate } else { $null }

    # Disco MBR nao tem GUID de disco/particoes: usa assinatura MBR e o mapa de particoes.
    $diskGuidValue = if ($disk) { [string]$disk.Guid } else { '' }
    if (-not $diskGuidValue -and $disk) {
        try {
            $drive = Get-CimInstance Win32_DiskDrive -Filter "Index=$($disk.Number)" -ErrorAction Stop
            if ($drive -and $drive.Signature) { $diskGuidValue = 'MBR-SIG-' + $drive.Signature }
        } catch { }
    }
    $partitionValue = (($partitions | ForEach-Object { $_.Guid } | Where-Object { $_ } | Sort-Object) -join ';')
    if (-not $partitionValue -and $partitions.Count -gt 0) {
        $partitionValue = (($partitions | Sort-Object Offset | ForEach-Object {
            "$($_.Offset)|$($_.Size)|$($_.Type)|$($_.MbrType)" }) -join ';')
    }
    $identifiers = [ordered]@{
        DiskSerial     = New-NZIdEntry $(if ($disk) { $disk.SerialNumber })
        DiskGuid       = New-NZIdEntry $diskGuidValue
        VolumeGuid     = New-NZIdEntry $(if ($volume) { $volume.UniqueId })
        VolumeSerial   = New-NZIdEntry $(if ($logical) { $logical.VolumeSerialNumber })
        PartitionGuids = New-NZIdEntry $partitionValue
        MachineGuid    = New-NZIdEntry (Get-NZRegValue 'HKLM:\SOFTWARE\Microsoft\Cryptography' 'MachineGuid')
        MachineSid     = New-NZIdEntry $machineSid
        SusClientId    = New-NZIdEntry (Get-NZRegValue 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate' 'SusClientId')
        SqMachineId    = New-NZIdEntry (Get-NZRegValue 'HKLM:\SOFTWARE\Microsoft\SQMClient' 'MachineId')
        ProductId      = New-NZIdEntry (Get-NZRegValue 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' 'ProductId')
        SystemUuid     = New-NZIdEntry $uuid
        BaseboardSerial = New-NZIdEntry $baseboardSerial
        BiosSerial     = New-NZIdEntry $biosSerial
        TpmEkHash      = New-NZIdEntry $tpmEk
        MacAddresses   = New-NZIdEntry ($macs -join ';')
        InstallDate    = New-NZIdEntry $installDate
    }

    $artifacts = [ordered]@{
        ImageState = Get-NZRegValue 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Setup\State' 'ImageState'
        SetupInProgress = Get-NZRegValue 'HKLM:\SYSTEM\Setup' 'SystemSetupInProgress'
        PantherSetupLogDate = $null; SysprepLogDate = $null
        CloneTools = @(); EventLogCleared90d = $null; TimeChanges90d = $null
        ShadowCopies = $null; OldestShadowCopy = $null
        ActivationStatus = $null; BcdHash = $null; UsnJournalHash = $null
        BitLockerProtectorsHash = $null
    }
    if ($IncludeArtifacts) {
        foreach ($pair in @(@('PantherSetupLogDate', "$env:SystemRoot\Panther\setupact.log"),
                            @('SysprepLogDate', "$env:SystemRoot\System32\Sysprep\Panther\setupact.log"))) {
            try {
                $item = Get-Item -LiteralPath $pair[1] -ErrorAction Stop
                $artifacts[$pair[0]] = $item.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss')
            } catch { }
        }
        $clonePattern = 'Macrium|Acronis|AOMEI|EaseUS|Clonezilla|Norton Ghost|Paragon|MiniTool|DiskGenius|Veeam Agent|Redo Rescue|Rescuezilla'
        $artifacts.CloneTools = @($SoftwareNames | Where-Object { $_ -match $clonePattern } | Select-Object -Unique)
        $since90 = (Get-Date).AddDays(-90)
        try {
            $artifacts.EventLogCleared90d = @(Get-WinEvent -FilterHashtable @{ LogName = 'Security'; Id = 1102; StartTime = $since90 } -ErrorAction Stop).Count
        } catch {
            if ($_.Exception.Message -match 'No events were found|Nenhum evento') { $artifacts.EventLogCleared90d = 0 }
            else { [void]$notChecked.Add('Limpeza do registro de eventos (90 dias)') }
        }
        try {
            $artifacts.TimeChanges90d = @(Get-WinEvent -FilterHashtable @{ LogName = 'Security'; Id = 4616; StartTime = $since90 } -ErrorAction Stop).Count
        } catch {
            if ($_.Exception.Message -match 'No events were found|Nenhum evento') { $artifacts.TimeChanges90d = 0 }
        }
        try {
            $shadows = @(Get-CimInstance Win32_ShadowCopy -ErrorAction Stop | Sort-Object InstallDate)
            $artifacts.ShadowCopies = $shadows.Count
            if ($shadows.Count -gt 0) { $artifacts.OldestShadowCopy = To-Iso $shadows[0].InstallDate }
        } catch { [void]$notChecked.Add('Cópias de sombra (VSS)') }
        try {
            $lic = Get-CimInstance SoftwareLicensingProduct -ErrorAction Stop |
                Where-Object { $_.PartialProductKey -and $_.Name -match 'Windows' } | Select-Object -First 1
            if ($lic) { $artifacts.ActivationStatus = [int]$lic.LicenseStatus }
        } catch { [void]$notChecked.Add('Estado de ativação do Windows') }
        try {
            $bcd = (& "$env:SystemRoot\System32\bcdedit.exe" /enum all 2>$null | Out-String)
            $guids = [regex]::Matches($bcd, '\{[0-9a-fA-F-]{36}\}') | ForEach-Object { $_.Value } | Sort-Object -Unique
            if ($guids) { $artifacts.BcdHash = Get-NZHash ($guids -join ';') }
        } catch { [void]$notChecked.Add('Identificadores de inicialização (BCD)') }
        try {
            $usn = (& "$env:SystemRoot\System32\fsutil.exe" usn queryjournal $sysDrive 2>$null | Out-String)
            $m = [regex]::Match($usn, '0x[0-9a-fA-F]{8,}')
            if ($m.Success) { $artifacts.UsnJournalHash = Get-NZHash $m.Value }
        } catch { [void]$notChecked.Add('Diário USN do volume') }
        try {
            $bl = Get-BitLockerVolume -MountPoint $sysDrive -ErrorAction Stop
            $ids = @($bl.KeyProtector | ForEach-Object { $_.KeyProtectorId } | Sort-Object)
            if ($ids.Count -gt 0) { $artifacts.BitLockerProtectorsHash = Get-NZHash ($ids -join ';') }
        } catch { }
    }

    $hashMaterial = ($identifiers.Keys | ForEach-Object { "$_=$($identifiers[$_].Hash)" }) -join '|'
    [pscustomobject]@{
        Schema = 'NZCA-FP-1.0'
        CollectedAt = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
        ComputerName = $env:COMPUTERNAME
        Identifiers = [pscustomobject]$identifiers
        Hardware = [pscustomobject]@{
            DiskModel = if ($disk) { $disk.Model } else { $null }
            DiskSizeGB = if ($disk) { [math]::Round($disk.Size / 1GB, 1) } else { $null }
            DiskBusType = if ($disk) { [string]$disk.BusType } else { $null }
            MacCount = $macs.Count
            InstallDate = $installDate
        }
        Artifacts = [pscustomobject]$artifacts
        NotChecked = @($notChecked | Select-Object -Unique)
        FingerprintHash = Get-NZHash $hashMaterial
    }
}

function Set-NZAgentAcl([string]$Path) {
    # Somente Administradores e SYSTEM: o snapshot contem inventario sensivel e
    # o script e executado como SYSTEM pela tarefa agendada.
    try {
        $acl = Get-Acl -LiteralPath $Path
        $acl.SetAccessRuleProtection($true, $false)
        foreach ($rule in @($acl.Access)) { [void]$acl.RemoveAccessRule($rule) }
        foreach ($sid in @('S-1-5-18', 'S-1-5-32-544')) {
            $identity = New-Object Security.Principal.SecurityIdentifier($sid)
            $inherit = [Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit'
            $rule = New-Object Security.AccessControl.FileSystemAccessRule($identity, 'FullControl', $inherit, 'None', 'Allow')
            $acl.AddAccessRule($rule)
        }
        Set-Acl -LiteralPath $Path -AclObject $acl
    } catch {
        Write-Warning "Não foi possível restringir as permissões de $Path : $($_.Exception.Message)"
    }
}

function Save-NZSnapshot {
    $dir = Split-Path -Parent $OutputPath
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    Set-NZAgentAcl $dir
    $report = Get-NZAgentReport
    $tmp = Join-Path $dir ('.snapshot-' + [guid]::NewGuid().ToString('N') + '.tmp')
    $report | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $tmp -Encoding UTF8
    Move-Item -LiteralPath $tmp -Destination $OutputPath -Force
    return $OutputPath
}

switch ($Mode) {
    'Install' {
        New-Item -ItemType Directory -Path $InstallPath -Force | Out-Null
        Set-NZAgentAcl $InstallPath
        $installedAgent = Join-Path $InstallPath 'NZCA-Agent.ps1'
        Copy-Item -LiteralPath $PSCommandPath -Destination $installedAgent -Force
        $action = New-ScheduledTaskAction -Execute 'PowerShell.exe' -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$installedAgent`" -Mode Snapshot -Profile Quick"
        $triggerStartup = New-ScheduledTaskTrigger -AtStartup
        $triggerRepeat = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(2) `
            -RepetitionInterval (New-TimeSpan -Minutes $IntervalMinutes) `
            -RepetitionDuration (New-TimeSpan -Days 3650)
        $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
        $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -MultipleInstances IgnoreNew `
            -ExecutionTimeLimit (New-TimeSpan -Minutes 15)
        Register-ScheduledTask -TaskName 'NZ Cyber Audit Agent' -Action $action `
            -Trigger @($triggerStartup, $triggerRepeat) -Principal $principal -Settings $settings `
            -Description 'Coleta defensiva local do NZ CYBER AUDIT (somente leitura)' -Force | Out-Null
        $snapshot = Save-NZSnapshot
        Write-Host "Agente instalado em $InstallPath (coleta rapida a cada $IntervalMinutes min e na inicializacao)." -ForegroundColor Green
        Write-Host "Snapshot inicial: $snapshot"
        Write-Host 'Nenhuma porta nova foi aberta. A auditoria remota usa o WinRM do proprio Windows, com conta autorizada.'
    }
    'Uninstall' {
        try { Unregister-ScheduledTask -TaskName 'NZ Cyber Audit Agent' -Confirm:$false -ErrorAction Stop } catch { }
        Remove-Item -LiteralPath (Join-Path $InstallPath 'NZCA-Agent.ps1') -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath (Join-Path $InstallPath 'snapshot.json') -Force -ErrorAction SilentlyContinue
        Write-Host 'Agente e tarefa agendada removidos.'
    }
    'Snapshot' { Save-NZSnapshot }
    'Fingerprint' { Get-NZFingerprint -IncludeArtifacts $true | ConvertTo-Json -Depth 8 }
    default { Get-NZAgentReport | ConvertTo-Json -Depth 10 }
}
