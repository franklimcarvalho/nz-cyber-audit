# NZ CYBER AUDIT 5.3 PRO - funções centrais (auditoria, rede, relatórios)
# Windows PowerShell 5.1+. Somente leitura / descoberta autorizada.
$ErrorActionPreference = 'Continue'

function Get-NZLocalAudit {
    param([ValidateSet('Quick','Full')][string]$Profile = 'Full')
    $agent = Join-Path $PSScriptRoot '..\Agent\NZCA-Agent.ps1'
    if (-not (Test-Path -LiteralPath $agent)) { throw "Agente não encontrado: $agent" }
    $raw = & $agent -Mode Collect -Profile $Profile
    return ($raw | ConvertFrom-Json)
}

function Invoke-NZRemoteAudit {
    param([Parameter(Mandatory)][string]$ComputerName, [pscredential]$Credential,
          [ValidateSet('Quick','Full')][string]$Profile = 'Full')
    $invokeParams = @{ ComputerName = $ComputerName; ErrorAction = 'Stop'; ArgumentList = $Profile }
    if ($Credential) { $invokeParams.Credential = $Credential }
    Invoke-Command @invokeParams -ScriptBlock {
        param($Profile)
        $agent = Join-Path $env:ProgramData 'NZCyberAudit\NZCA-Agent.ps1'
        if (-not (Test-Path -LiteralPath $agent)) {
            throw "Agente NZ CYBER AUDIT não instalado neste computador ($agent). Copie a pasta Agent e execute INSTALAR-AGENTE.bat como Administrador."
        }
        $json = & $agent -Mode Collect -Profile $Profile
        $json | ConvertFrom-Json
    }
}

function Test-NZRemoteConnection {
    param([Parameter(Mandatory)][string]$ComputerName)
    $ping = $false
    try { $ping = Test-Connection -ComputerName $ComputerName -Count 1 -Quiet -ErrorAction Stop } catch { }
    $wsman = $false; $wsmanError = ''
    try { $null = Test-WSMan -ComputerName $ComputerName -ErrorAction Stop; $wsman = $true }
    catch { $wsmanError = $_.Exception.Message }
    [pscustomobject]@{ ComputerName = $ComputerName; Ping = $ping; WinRmResponding = $wsman; WinRmError = $wsmanError }
}

function Get-NZLocalNetworkCidr {
    # Descobre a rede local principal (ex.: 192.168.1.0/24) para preencher o scanner sozinho.
    try {
        $cfg = Get-NetIPConfiguration -ErrorAction Stop |
            Where-Object { $_.IPv4Address -and $_.IPv4DefaultGateway } | Select-Object -First 1
        if (-not $cfg) { return $null }
        $addr = $cfg.IPv4Address | Select-Object -First 1
        $ip = [Net.IPAddress]::Parse($addr.IPAddress)
        $prefix = [int]$addr.PrefixLength
        if ($prefix -lt 16 -or $prefix -gt 30) { $prefix = 24 }
        $bytes = $ip.GetAddressBytes(); [Array]::Reverse($bytes)
        $value = [BitConverter]::ToUInt32($bytes, 0)
        $mask = [uint32]([math]::Pow(2, 32) - [math]::Pow(2, 32 - $prefix))
        $network = $value -band $mask
        $nb = [BitConverter]::GetBytes([uint32]$network); [Array]::Reverse($nb)
        return ('{0}/{1}' -f ([Net.IPAddress]::new($nb)).ToString(), $prefix)
    } catch { return $null }
}

function ConvertTo-NZNetworkRange {
    param([Parameter(Mandatory)][string]$Cidr)
    if ($Cidr -notmatch '^((25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(25[0-5]|2[0-4]\d|1?\d?\d)/(\d|[12]\d|3[0-2])$') {
        throw 'Rede invalida. Exemplo: 192.168.1.0/24'
    }
    $ip, $prefix = $Cidr.Split('/'); $n = [int]$prefix
    $bytes = [Net.IPAddress]::Parse($ip).GetAddressBytes(); [Array]::Reverse($bytes)
    $base = [BitConverter]::ToUInt32($bytes, 0)
    $mask = if ($n -eq 0) { [uint32]0 } else { [uint32]([math]::Pow(2, 32) - [math]::Pow(2, 32 - $n)) }
    $network = $base -band $mask
    $count = [math]::Pow(2, 32 - $n)
    if ($count -gt 4096) { throw 'Faixa muito grande. O limite e 4096 endereços por varredura (use /20 ou menor).' }
    $list = New-Object System.Collections.ArrayList
    for ($i = 1; $i -lt ($count - 1); $i++) {
        $v = [uint32]($network + $i); $b = [BitConverter]::GetBytes($v); [Array]::Reverse($b)
        [void]$list.Add(([Net.IPAddress]::new($b)).ToString())
    }
    return $list
}

function Get-NZPortPresets {
    [ordered]@{
        'Rápido (recomendado)' = @(80, 443, 445, 3389, 5985, 22, 9100, 631)
        'Completo' = @(21, 22, 23, 53, 80, 135, 139, 443, 445, 631, 1433, 3306, 3389, 5900, 5985, 5986, 8080, 8443, 9100)
        'Somente Windows' = @(135, 139, 445, 3389, 5985, 5986)
    }
}

function Invoke-NZNetworkScan {
    param(
        [Parameter(Mandatory)][string]$Cidr,
        [int]$TimeoutMs = 300,
        [int[]]$Ports = @(80, 443, 445, 3389, 5985, 22, 9100, 631),
        $Progress = $null   # hashtable sincronizada opcional: Done / Total
    )
    $addresses = ConvertTo-NZNetworkRange $Cidr
    if ($Progress) { $Progress.Total = $addresses.Count; $Progress.Done = 0 }

    $worker = {
        param($Ip, $Ports, $TimeoutMs)
        $open = @()
        foreach ($port in $Ports) {
            $client = New-Object Net.Sockets.TcpClient
            try {
                $iar = $client.BeginConnect($Ip, $port, $null, $null)
                if ($iar.AsyncWaitHandle.WaitOne($TimeoutMs, $false) -and $client.Connected) { $open += $port }
            } catch { } finally { $client.Close() }
        }
        $ping = $false
        try {
            $pinger = New-Object Net.NetworkInformation.Ping
            $reply = $pinger.Send($Ip, $TimeoutMs)
            $ping = ($reply.Status -eq 'Success')
        } catch { }
        if (-not $ping -and $open.Count -eq 0) { return $null }
        $name = ''
        try { $name = [Net.Dns]::GetHostEntry($Ip).HostName } catch { }
        [pscustomobject]@{ IP = $Ip; HostName = $name; Ping = $ping; OpenPorts = $open }
    }

    $pool = [RunspaceFactory]::CreateRunspacePool(1, 48)
    $pool.Open()
    $jobs = New-Object System.Collections.ArrayList
    foreach ($ip in $addresses) {
        $ps = [PowerShell]::Create()
        $ps.RunspacePool = $pool
        [void]$ps.AddScript($worker).AddArgument($ip).AddArgument($Ports).AddArgument($TimeoutMs)
        [void]$jobs.Add([pscustomobject]@{ PS = $ps; Handle = $ps.BeginInvoke() })
    }
    $found = New-Object System.Collections.ArrayList
    foreach ($job in $jobs) {
        try {
            $result = $job.PS.EndInvoke($job.Handle)
            foreach ($r in $result) { if ($r) { [void]$found.Add($r) } }
        } catch { }
        $job.PS.Dispose()
        if ($Progress) { $Progress.Done = [int]$Progress.Done + 1 }
    }
    $pool.Close(); $pool.Dispose()

    # MAC a partir da tabela ARP local (depois do ping, os vizinhos aparecem nela)
    $macByIp = @{}
    try {
        foreach ($line in (& arp -a)) {
            if ($line -match '(\d+\.\d+\.\d+\.\d+)\s+([0-9a-fA-F]{2}(?:-[0-9a-fA-F]{2}){5})') {
                $macByIp[$Matches[1]] = $Matches[2].ToUpper()
            }
        }
    } catch { }

    $portNames = @{ 21='FTP'; 22='SSH'; 23='Telnet'; 53='DNS'; 80='Web'; 135='RPC'; 139='NetBIOS'; 443='Web seguro';
        445='Pastas Windows'; 631='Impressão'; 1433='SQL Server'; 3306='MySQL'; 3389='Área de Trabalho Remota';
        5900='VNC'; 5985='WinRM'; 5986='WinRM seguro'; 8080='Web alt.'; 8443='Web seguro alt.'; 9100='Impressora' }

    $devices = foreach ($d in $found) {
        $ports = @($d.OpenPorts)
        $type = 'Dispositivo de rede'
        if ($ports -contains 9100 -or $ports -contains 631) { $type = 'Provável impressora' }
        elseif ($ports -contains 445 -or $ports -contains 3389 -or $ports -contains 5985) { $type = 'Provável computador Windows' }
        elseif ($ports -contains 22) { $type = 'Provável Linux/servidor' }
        elseif ($d.IP -match '\.1$' -and ($ports -contains 80 -or $ports -contains 443)) { $type = 'Provável roteador/gateway' }
        elseif ($ports -contains 80 -or $ports -contains 443) { $type = 'Equipamento com página web' }
        $alerts = @()
        if ($ports -contains 23) { $alerts += 'Telnet aberto (sem criptografia)' }
        if ($ports -contains 21) { $alerts += 'FTP aberto' }
        if ($ports -contains 3389) { $alerts += 'Área de Trabalho Remota acessível na rede' }
        if ($ports -contains 5900) { $alerts += 'VNC acessível na rede' }
        [pscustomobject]@{
            IP = $d.IP; HostName = $d.HostName; MacAddress = $macByIp[$d.IP]
            Type = $type; Ping = if ($d.Ping) { 'Responde' } else { 'Não responde ao ping' }
            OpenTCPPorts = ($ports -join ', ')
            Services = (($ports | ForEach-Object { $portNames[[int]$_] }) -join ', ')
            Alerts = ($alerts -join '; ')
            CheckedAt = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
        }
    }
    return @($devices | Sort-Object { [version]$_.IP })
}

function Export-NZNetworkScan {
    param([Parameter(Mandatory)]$Devices, [string]$Cidr,
          [string]$Directory = (Join-Path $PSScriptRoot '..\Reports'))
    New-Item -ItemType Directory -Path $Directory -Force | Out-Null
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $csv = Join-Path $Directory "NZCA-Rede-$stamp.csv"
    @($Devices) | Export-Csv $csv -NoTypeInformation -Encoding UTF8
    return $csv
}

function ConvertTo-NZHtmlText($Value) {
    if ($null -eq $Value) { return '' }
    return [Net.WebUtility]::HtmlEncode([string]$Value)
}

function Get-NZSeverityDisplay($Severity) {
    switch ($Severity) { 'Critico' { 'Crítico' } 'Medio' { 'Médio' } default { $Severity } }
}

function Get-NZActionPlan {
    # Agrupa os achados em prazos de ação (para o cliente saber por onde começar).
    param([Parameter(Mandatory)]$Report)
    $f = @($Report.Findings)
    [pscustomobject]@{
        Imediato = @($f | Where-Object { $_.Severity -in @('Critico', 'Alto') })
        EmAte30Dias = @($f | Where-Object { $_.Severity -eq 'Medio' })
        QuandoPossivel = @($f | Where-Object { $_.Severity -eq 'Baixo' })
    }
}

function Export-NZReport {
    param([Parameter(Mandatory)]$Report,
          [string]$Directory = (Join-Path $PSScriptRoot '..\Reports'))
    New-Item -ItemType Directory -Path $Directory -Force | Out-Null
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $safeName = ($Report.ComputerName -replace '[^\w\-]', '_')
    if ($Report.ClientName) { $safeName = (($Report.ClientName -replace '[^\w\-]', '_') + '-' + $safeName) }
    $base = Join-Path $Directory ("NZCA-{0}-{1}" -f $safeName, $stamp)
    $suffix = 2
    while (Test-Path -LiteralPath ($base + '.json')) {
        $base = Join-Path $Directory ("NZCA-{0}-{1}-{2}" -f $safeName, $stamp, $suffix); $suffix++
    }

    # JSON completo (para comparar auditorias depois)
    $Report | ConvertTo-Json -Depth 10 | Set-Content ($base + '.json') -Encoding UTF8

    # CSV dos achados
    $rows = @($Report.Findings | ForEach-Object {
        [pscustomobject]@{ Computador = $Report.ComputerName; Data = $Report.CollectedAt
            Gravidade = (Get-NZSeverityDisplay $_.Severity); Categoria = $_.Category; Problema = $_.Title
            Detalhe = $_.Detail; OQueFazer = $_.Recommendation }
    })
    if ($rows.Count -eq 0) {
        $rows = @([pscustomobject]@{ Computador = $Report.ComputerName; Data = $Report.CollectedAt
            Gravidade = 'Info'; Categoria = 'Geral'; Problema = 'Nenhum problema automático encontrado'
            Detalhe = 'Isso não prova que o computador esta limpo.'; OQueFazer = 'Mantenha atualizações e antivírus em dia.' })
    }
    $rows | Export-Csv ($base + '.csv') -NoTypeInformation -Encoding UTF8

    # Resumo em texto simples, pronto para enviar ao cliente (sem listas tecnicas)
    $txt = New-Object System.Collections.ArrayList
    [void]$txt.Add('NZ CYBER AUDIT 5.3 PRO - RESUMO DA VERIFICAÇÃO DE SEGURANÇA')
    if ($Report.ClientName) { [void]$txt.Add(('Cliente: {0}' -f $Report.ClientName)) }
    if ($Report.Technician) { [void]$txt.Add(('Técnico: {0}' -f $Report.Technician)) }
    if ($Report.ServiceOrder) { [void]$txt.Add(('Ordem de serviço: {0}' -f $Report.ServiceOrder)) }
    [void]$txt.Add(('Computador: {0}   Data: {1}' -f $Report.ComputerName, $Report.CollectedAt))
    [void]$txt.Add(('Sistema: {0} (build {1})' -f $Report.OS.Caption, $Report.OS.Build))
    [void]$txt.Add(('NOTA DE SEGURANÇA: {0}/100 - {1}' -f $Report.Score, $Report.Grade))
    [void]$txt.Add(('Achados: {0} crítico(s), {1} alto(s), {2} médio(s), {3} baixo(s), {4} informação(ões)' -f `
        $Report.FindingCounts.Critico, $Report.FindingCounts.Alto, $Report.FindingCounts.Medio, $Report.FindingCounts.Baixo, $Report.FindingCounts.Info))
    if ($Report.CloneForensics) {
        [void]$txt.Add(('Impressão digital anti-clonagem: {0}' -f $Report.CloneForensics.FingerprintHash))
    }
    $plan = Get-NZActionPlan $Report
    if (@($Report.Findings | Where-Object { $_.Severity -ne 'Info' }).Count -gt 0) {
        [void]$txt.Add('')
        [void]$txt.Add('PLANO DE AÇÃO:')
        [void]$txt.Add(('  Resolver agora (crítico/alto): {0} item(ns)' -f @($plan.Imediato).Count))
        [void]$txt.Add(('  Resolver em até 30 dias (médio): {0} item(ns)' -f @($plan.EmAte30Dias).Count))
        [void]$txt.Add(('  Quando possível (baixo): {0} item(ns)' -f @($plan.QuandoPossivel).Count))
        foreach ($f in @($plan.Imediato | Select-Object -First 3)) { [void]$txt.Add(('  Comece por: {0}' -f $f.Title)) }
    }
    [void]$txt.Add('')
    if (@($Report.Findings).Count -eq 0) {
        [void]$txt.Add('Nenhum problema foi encontrado nas verificações automáticas. Isso não e garantia absoluta: mantenha o Windows e o antivírus atualizados.')
    } else {
        [void]$txt.Add('O QUE PRECISA DE ATENÇÃO (do mais grave para o menos grave):')
        $i = 0
        foreach ($f in $Report.Findings) {
            $i++
            [void]$txt.Add('')
            [void]$txt.Add(('{0}. [{1}] {2}' -f $i, (Get-NZSeverityDisplay $f.Severity).ToUpper(), $f.Title))
            [void]$txt.Add(('   {0}' -f $f.Detail))
            [void]$txt.Add(('   O que fazer: {0}' -f $f.Recommendation))
        }
    }
    if (@($Report.NotChecked).Count -gt 0) {
        [void]$txt.Add('')
        [void]$txt.Add('NÃO FOI POSSÍVEL VERIFICAR NESTA EXECUÇÃO:')
        foreach ($n in $Report.NotChecked) { [void]$txt.Add((' - {0}' -f $n)) }
        [void]$txt.Add('Dica: executar como Administrador libera a maioria dessas verificações.')
    }
    [void]$txt.Add('')
    [void]$txt.Add('Observação: esta verificação é um inventário defensivo de configuração. Ela não substitui antivírus/EDR nem perícia forense, e um item listado não prova invasão.')
    ($txt -join "`r`n") | Set-Content ($base + '-resumo.txt') -Encoding UTF8

    # HTML completo e imprimivel
    $sevColor = @{ Critico = '#ff4d6d'; Alto = '#ff8c42'; Medio = '#ffd166'; Baixo = '#4cc9f0'; Info = '#9db4c8' }
    $scoreColor = if ($Report.Score -ge 90) { '#2ee66b' } elseif ($Report.Score -ge 75) { '#8be04e' } elseif ($Report.Score -ge 55) { '#ffd166' } elseif ($Report.Score -ge 35) { '#ff8c42' } else { '#ff4d6d' }
    $sb = New-Object Text.StringBuilder
    [void]$sb.AppendLine('<!DOCTYPE html><html lang="pt-BR"><head><meta charset="utf-8">')
    [void]$sb.AppendLine('<meta name="viewport" content="width=device-width, initial-scale=1">')
    [void]$sb.AppendLine(('<title>NZ CYBER AUDIT 5.3 PRO - {0}</title>' -f (ConvertTo-NZHtmlText $Report.ComputerName)))
    [void]$sb.AppendLine(@'
<style>
body{font:15px/1.55 "Segoe UI",Arial,sans-serif;margin:0;background:#07111f;color:#e5eef8}
.wrap{max-width:1020px;margin:0 auto;padding:28px 20px 60px}
h1{color:#00c8ff;margin:0;font-size:30px;letter-spacing:1px}
h2{color:#00c8ff;border-bottom:1px solid #1d3a55;padding-bottom:6px;margin-top:36px}
.sub{color:#9db4c8;margin:4px 0 22px}
.cards{display:flex;gap:14px;flex-wrap:wrap}
.card{background:#0d1d31;border:1px solid #1d3a55;border-radius:14px;padding:16px 20px;min-width:150px;flex:1}
.card .big{font-size:40px;font-weight:800;line-height:1}
.card .lbl{color:#9db4c8;font-size:13px;text-transform:uppercase;letter-spacing:1px}
table{border-collapse:collapse;width:100%;margin:12px 0;background:#0d1d31}
td,th{padding:9px 11px;border:1px solid #1d3a55;text-align:left;vertical-align:top}
th{background:#12314f;color:#bfe6ff}
.badge{display:inline-block;padding:2px 10px;border-radius:999px;font-weight:700;color:#07111f;font-size:12px}
.rec{color:#b7f0c9}
.small{color:#9db4c8;font-size:13px}
details{margin:10px 0;background:#0d1d31;border:1px solid #1d3a55;border-radius:10px;padding:10px 14px}
summary{cursor:pointer;color:#00c8ff;font-weight:700}
@media print{body{background:#fff;color:#111}.card,table,details{background:#fff}td,th{border-color:#bbb}th{background:#e8f2fb;color:#111}h1,h2{color:#005f86}.sub,.small,.card .lbl{color:#444}.rec{color:#0a6b2d}}
</style></head><body><div class="wrap">
'@)
    [void]$sb.AppendLine('<h1>NZ CYBER AUDIT <span style="font-size:16px">5.3 PRO</span></h1>')
    $metaParts = @()
    if ($Report.ClientName) { $metaParts += ('Cliente: <b>{0}</b>' -f (ConvertTo-NZHtmlText $Report.ClientName)) }
    if ($Report.Technician) { $metaParts += ('Técnico: {0}' -f (ConvertTo-NZHtmlText $Report.Technician)) }
    if ($Report.ServiceOrder) { $metaParts += ('OS: {0}' -f (ConvertTo-NZHtmlText $Report.ServiceOrder)) }
    if ($metaParts.Count -gt 0) { [void]$sb.AppendLine(('<p class="sub">{0}</p>' -f ($metaParts -join ' &middot; '))) }
    [void]$sb.AppendLine(('<p class="sub">Verificação de segurança de <b>{0}</b> em {1} &middot; {2} (build {3}) &middot; Usuário: {4} &middot; Administrador: {5}</p>' -f `
        (ConvertTo-NZHtmlText $Report.ComputerName), (ConvertTo-NZHtmlText $Report.CollectedAt),
        (ConvertTo-NZHtmlText $Report.OS.Caption), (ConvertTo-NZHtmlText $Report.OS.Build),
        (ConvertTo-NZHtmlText $Report.User), $(if ($Report.IsAdmin) { 'sim' } else { 'não' })))
    [void]$sb.AppendLine('<div class="cards">')
    [void]$sb.AppendLine(('<div class="card"><div class="lbl">Nota de segurança</div><div class="big" style="color:{0}">{1}<span style="font-size:18px">/100</span></div><div>{2}</div></div>' -f $scoreColor, $Report.Score, (ConvertTo-NZHtmlText $Report.Grade)))
    foreach ($sev in @('Critico','Alto','Medio','Baixo','Info')) {
        [void]$sb.AppendLine(('<div class="card"><div class="lbl">{0}</div><div class="big" style="color:{1}">{2}</div></div>' -f (Get-NZSeverityDisplay $sev), $sevColor[$sev], $Report.FindingCounts.$sev))
    }
    [void]$sb.AppendLine('</div>')

    $planH = Get-NZActionPlan $Report
    if (@($planH.Imediato).Count + @($planH.EmAte30Dias).Count + @($planH.QuandoPossivel).Count -gt 0) {
        [void]$sb.AppendLine('<h2>Plano de ação</h2><div class="cards">')
        [void]$sb.AppendLine(('<div class="card"><div class="lbl">Resolver agora</div><div class="big" style="color:#ff4d6d">{0}</div><div class="small">crítico/alto</div></div>' -f @($planH.Imediato).Count))
        [void]$sb.AppendLine(('<div class="card"><div class="lbl">Em até 30 dias</div><div class="big" style="color:#ffd166">{0}</div><div class="small">médio</div></div>' -f @($planH.EmAte30Dias).Count))
        [void]$sb.AppendLine(('<div class="card"><div class="lbl">Quando possível</div><div class="big" style="color:#4cc9f0">{0}</div><div class="small">baixo</div></div>' -f @($planH.QuandoPossivel).Count))
        [void]$sb.AppendLine('</div>')
        if (@($planH.Imediato).Count -gt 0) {
            [void]$sb.AppendLine('<p><b>Comece por:</b></p><ol>')
            foreach ($f in @($planH.Imediato | Select-Object -First 5)) {
                [void]$sb.AppendLine(('<li><b>{0}</b> &mdash; <span class="rec">{1}</span></li>' -f (ConvertTo-NZHtmlText $f.Title), (ConvertTo-NZHtmlText $f.Recommendation)))
            }
            [void]$sb.AppendLine('</ol>')
        }
    }
    [void]$sb.AppendLine('<h2>O que precisa de atenção</h2>')
    if (@($Report.Findings).Count -eq 0) {
        [void]$sb.AppendLine('<p>Nenhum problema encontrado nas verificações automáticas. Isso não prova que o computador esta limpo; mantenha atualizações e antivírus em dia.</p>')
    } else {
        [void]$sb.AppendLine('<table><tr><th>Gravidade</th><th>Problema</th><th>Detalhe</th><th>O que fazer</th></tr>')
        foreach ($f in $Report.Findings) {
            [void]$sb.AppendLine(('<tr><td><span class="badge" style="background:{0}">{1}</span><div class="small">{2}</div></td><td><b>{3}</b></td><td>{4}</td><td class="rec">{5}</td></tr>' -f `
                $sevColor[$f.Severity], (ConvertTo-NZHtmlText (Get-NZSeverityDisplay $f.Severity)), (ConvertTo-NZHtmlText $f.Category),
                (ConvertTo-NZHtmlText $f.Title), (ConvertTo-NZHtmlText $f.Detail), (ConvertTo-NZHtmlText $f.Recommendation)))
        }
        [void]$sb.AppendLine('</table>')
    }
    if (@($Report.NotChecked).Count -gt 0) {
        [void]$sb.AppendLine('<h2>Não foi possível verificar</h2><ul>')
        foreach ($n in $Report.NotChecked) { [void]$sb.AppendLine(('<li>{0}</li>' -f (ConvertTo-NZHtmlText $n))) }
        [void]$sb.AppendLine('</ul><p class="small">Executar como Administrador libera a maioria dessas verificações.</p>')
    }

    function Add-NZHtmlTable {
        param($Builder, [string]$Title, $Rows, [string[]]$Columns)
        [void]$Builder.AppendLine(('<details><summary>{0} ({1})</summary>' -f (ConvertTo-NZHtmlText $Title), @($Rows).Count))
        if (@($Rows).Count -eq 0) { [void]$Builder.AppendLine('<p class="small">Nada localizado.</p></details>'); return }
        [void]$Builder.AppendLine('<table><tr>' + (($Columns | ForEach-Object { '<th>{0}</th>' -f (ConvertTo-NZHtmlText $_) }) -join '') + '</tr>')
        foreach ($r in $Rows) {
            [void]$Builder.AppendLine('<tr>' + (($Columns | ForEach-Object { '<td>{0}</td>' -f (ConvertTo-NZHtmlText $r.$_) }) -join '') + '</tr>')
        }
        [void]$Builder.AppendLine('</table></details>')
    }
    if ($Report.CloneForensics) {
        $cf = $Report.CloneForensics
        [void]$sb.AppendLine('<h2>Impressão digital anti-clonagem</h2>')
        [void]$sb.AppendLine(('<p class="small">Identificadores mascarados (comparação por hash SHA-256). Hash da impressão: {0}. Para saber se houve clonagem/troca de disco, compare com uma referência guardada na aba Clonagem do painel.</p>' -f (ConvertTo-NZHtmlText $cf.FingerprintHash)))
        $idRows = @($cf.Identifiers.PSObject.Properties | ForEach-Object {
            [pscustomobject]@{ Identificador = $_.Name; Valor = $_.Value.Masked; Presente = $_.Value.Present } })
        Add-NZHtmlTable $sb 'Identificadores do PC e do Windows' $idRows @('Identificador','Valor','Presente')
    }
    [void]$sb.AppendLine('<h2>Inventário técnico</h2>')
    Add-NZHtmlTable $sb 'Usuários locais' $Report.LocalUsers @('Name','Enabled','LastLogon','PasswordLastSet')
    Add-NZHtmlTable $sb 'Administradores' $Report.LocalAdmins @('Name','ObjectClass','PrincipalSource')
    Add-NZHtmlTable $sb 'Programas de acesso remoto' $Report.RemoteAccessSoftware @('DisplayName','DisplayVersion','Publisher')
    Add-NZHtmlTable $sb 'Portas em escuta' $Report.Network.ListeningPorts @('LocalAddress','LocalPort','Process','PID')
    Add-NZHtmlTable $sb 'Conexões estabelecidas' $Report.Network.EstablishedConnections @('Process','RemoteAddress','RemotePort','LocalPort','PID')
    Add-NZHtmlTable $sb 'Pastas compartilhadas' $Report.Network.Shares @('Name','Path','Description')
    Add-NZHtmlTable $sb 'Inicialização com o Windows' $Report.Startup @('Name','Command','Location')
    Add-NZHtmlTable $sb 'Tarefas agendadas (fora da Microsoft)' $Report.ScheduledTasks @('TaskName','TaskPath','State','Actions')
    Add-NZHtmlTable $sb 'Programas instalados' $Report.Software @('DisplayName','DisplayVersion','Publisher','InstallDate')
    Add-NZHtmlTable $sb 'Serviços em execução' $Report.RunningServices @('DisplayName','Name','StartMode','StartName')
    [void]$sb.AppendLine('<p class="small">Relatório sensível: contém nomes de usuários, programas, processos e endereços de rede. Guarde com controle de acesso. Esta ferramenta é um inventário defensivo de configuração; não substitui antivírus/EDR nem perícia forense, e um item listado não prova invasão.</p>')
    [void]$sb.AppendLine('</div></body></html>')
    $sb.ToString() | Set-Content ($base + '.html') -Encoding UTF8

    return @(($base + '.html'), ($base + '-resumo.txt'), ($base + '.csv'), ($base + '.json'))
}

function Compare-NZAudits {
    # Compara dois relatórios JSON: nota, problemas novos e problemas resolvidos.
    param([Parameter(Mandatory)][string]$OlderJson, [Parameter(Mandatory)][string]$NewerJson)
    $old = Get-Content -LiteralPath $OlderJson -Raw | ConvertFrom-Json
    $new = Get-Content -LiteralPath $NewerJson -Raw | ConvertFrom-Json
    $oldCodes = @($old.Findings | ForEach-Object { $_.Code + '|' + $_.Title })
    $newCodes = @($new.Findings | ForEach-Object { $_.Code + '|' + $_.Title })
    [pscustomobject]@{
        ComputerName = $new.ComputerName
        OlderDate = $old.CollectedAt; NewerDate = $new.CollectedAt
        OlderScore = $old.Score; NewerScore = $new.Score
        ScoreDelta = ([int]$new.Score - [int]$old.Score)
        NewFindings = @($new.Findings | Where-Object { ($_.Code + '|' + $_.Title) -notin $oldCodes })
        ResolvedFindings = @($old.Findings | Where-Object { ($_.Code + '|' + $_.Title) -notin $newCodes })
    }
}

function Get-NZReportFiles {
    param([string]$Directory = (Join-Path $PSScriptRoot '..\Reports'))
    if (-not (Test-Path -LiteralPath $Directory)) { return @() }
    return @(Get-ChildItem -LiteralPath $Directory -File |
        Where-Object { $_.Name -ne '.gitkeep' } |
        Sort-Object LastWriteTime -Descending)
}

# ---------- Clientes / monitoramento de vários computadores ----------
function Get-NZRootPath { return (Split-Path -Parent $PSScriptRoot) }
function Get-NZEndpointsPath { return (Join-Path (Get-NZRootPath) 'Central\config\endpoints.json') }
function Get-NZDataPath { return (Join-Path (Get-NZRootPath) 'Data') }

function Get-NZEndpoints {
    param([string]$Path = (Get-NZEndpointsPath))
    if (-not (Test-Path -LiteralPath $Path)) { return @() }
    $raw = Get-Content -LiteralPath $Path -Raw
    if (-not $raw.Trim()) { return @() }
    $items = @($raw | ConvertFrom-Json)
    return @($items | ForEach-Object {
        [pscustomobject]@{ ComputerName = [string]$_.ComputerName
            Enabled = [bool]$_.Enabled; Group = [string]$_.Group }
    } | Where-Object { $_.ComputerName })
}

function Save-NZEndpoints {
    param([Parameter(Mandatory)]$Endpoints, [string]$Path = (Get-NZEndpointsPath))
    $seen = @{}; $clean = @()
    foreach ($e in @($Endpoints)) {
        $name = ([string]$e.ComputerName).Trim()
        if (-not $name) { continue }
        if ($name -notmatch '^[A-Za-z0-9._-]+$') {
            throw "Nome de computador inválido: '$name'. Use letras, números, ponto, hífen ou sublinhado (ou um IP)."
        }
        $key = $name.ToLowerInvariant()
        if ($seen.ContainsKey($key)) { throw "Computador duplicado na lista: $name" }
        $seen[$key] = $true
        $clean += [pscustomobject]@{ ComputerName = $name; Enabled = [bool]$e.Enabled; Group = ([string]$e.Group).Trim() }
    }
    $dir = Split-Path -Parent $Path
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $tmp = $Path + '.tmp'
    ConvertTo-Json -InputObject @($clean) -Depth 4 | Set-Content -LiteralPath $tmp -Encoding UTF8
    Move-Item -LiteralPath $tmp -Destination $Path -Force
    return @($clean)
}

function Invoke-NZMonitorCycle {
    # Audita vários computadores em paralelo, com limite de tempo por máquina e
    # alertas sem duplicar: só registra problema novo, mudança de gravidade ou resolvido.
    param(
        $Endpoints = (Get-NZEndpoints),
        [pscredential]$Credential,
        [ValidateRange(30, 900)][int]$TimeoutSeconds = 180,
        [ValidateRange(1, 32)][int]$MaxParallel = 8,
        [string]$DataRoot = (Get-NZDataPath)
    )
    $targets = @($Endpoints | Where-Object { $_.Enabled })
    foreach ($sub in @('', 'Snapshots', 'Alerts', 'Reports')) {
        New-Item -ItemType Directory -Path (Join-Path $DataRoot $sub) -Force | Out-Null
    }
    $corePath = Join-Path $PSScriptRoot 'NZCA-Core.ps1'
    $worker = @'
param($Core, $Name, $Credential)
. $Core
if ($Name -eq 'localhost' -or $Name -eq $env:COMPUTERNAME) {
    Get-NZLocalAudit -Profile Quick
} else {
    Invoke-NZRemoteAudit -ComputerName $Name -Credential $Credential -Profile Quick
}
'@
    $pool = [RunspaceFactory]::CreateRunspacePool(1, $MaxParallel)
    $pool.Open()
    $jobs = @()
    foreach ($ep in $targets) {
        $ps = [PowerShell]::Create()
        $ps.RunspacePool = $pool
        [void]$ps.AddScript($worker).AddArgument($corePath).AddArgument([string]$ep.ComputerName).AddArgument($Credential)
        $jobs += [pscustomobject]@{ Endpoint = $ep; PS = $ps; Handle = $ps.BeginInvoke(); Started = Get-Date }
    }
    $reports = @{}
    $errors = @{}
    foreach ($job in $jobs) {
        $name = [string]$job.Endpoint.ComputerName
        $deadline = $job.Started.AddSeconds($TimeoutSeconds)
        while (-not $job.Handle.IsCompleted -and (Get-Date) -lt $deadline) { Start-Sleep -Milliseconds 250 }
        if (-not $job.Handle.IsCompleted) {
            try { $job.PS.Stop() } catch { }
            $errors[$name] = "Tempo limite de $TimeoutSeconds s excedido (máquina lenta, desligada ou WinRM sem resposta)."
        } else {
            try {
                $result = @($job.PS.EndInvoke($job.Handle)) | Select-Object -First 1
                $streamErrors = @($job.PS.Streams.Error)
                if ($result) { $reports[$name] = $result }
                elseif ($streamErrors.Count -gt 0) { $errors[$name] = $streamErrors[0].Exception.Message }
                else { $errors[$name] = 'A auditoria não retornou dados.' }
            } catch { $errors[$name] = $_.Exception.Message }
        }
        $job.PS.Dispose()
    }
    $pool.Close(); $pool.Dispose()

    # estado anterior dos alertas (para não repetir o mesmo alerta a cada ciclo)
    $statePath = Join-Path $DataRoot 'alert-state.json'
    $state = @{}
    if (Test-Path -LiteralPath $statePath) {
        try {
            $loaded = Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json
            foreach ($prop in $loaded.PSObject.Properties) { $state[$prop.Name] = $prop.Value }
        } catch { $state = @{} }
    }
    $alertsCsv = Join-Path $DataRoot 'Alerts\alerts.csv'
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $nowText = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    $results = @()
    foreach ($ep in $targets) {
        $name = [string]$ep.ComputerName
        if ($errors.ContainsKey($name)) {
            $results += [pscustomobject]@{ Computer = $name; Group = $ep.Group; Status = 'Falha'
                Score = $null; Grade = ''; Critico = $null; Alto = $null; Medio = $null
                NewAlerts = 0; Resolved = 0; CollectedAt = $nowText; Snapshot = ''; Error = $errors[$name] }
            continue
        }
        $report = $reports[$name]
        $safe = ($name -replace '[^\w\-]', '_')
        $snapshot = Join-Path $DataRoot ("Snapshots\$safe-$stamp.json")
        $report | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $snapshot -Encoding UTF8

        $current = @{}
        foreach ($f in @($report.Findings | Where-Object { $_.Severity -in @('Critico','Alto','Medio') })) {
            $current["$name|$($f.Code)|$($f.Title)"] = $f
        }
        $newCount = 0; $resolvedCount = 0
        foreach ($key in $current.Keys) {
            $f = $current[$key]
            if (-not $state.ContainsKey($key)) {
                [pscustomobject]@{ Time = $nowText; Computer = $name; Event = 'Novo'; Severity = $f.Severity
                    Code = $f.Code; Title = $f.Title; Detail = $f.Detail } |
                    Export-Csv $alertsCsv -NoTypeInformation -Append -Encoding UTF8
                $state[$key] = [pscustomobject]@{ Severity = $f.Severity; FirstSeen = $nowText; LastSeen = $nowText }
                $newCount++
            } else {
                if ($state[$key].Severity -ne $f.Severity) {
                    [pscustomobject]@{ Time = $nowText; Computer = $name; Event = 'Gravidade alterada'; Severity = $f.Severity
                        Code = $f.Code; Title = $f.Title; Detail = $f.Detail } |
                        Export-Csv $alertsCsv -NoTypeInformation -Append -Encoding UTF8
                    $newCount++
                }
                $state[$key] = [pscustomobject]@{ Severity = $f.Severity
                    FirstSeen = $state[$key].FirstSeen; LastSeen = $nowText }
            }
        }
        foreach ($key in @($state.Keys | Where-Object { $_ -like "$name|*" })) {
            if (-not $current.ContainsKey($key)) {
                $parts = $key -split '\|', 3
                [pscustomobject]@{ Time = $nowText; Computer = $name; Event = 'Resolvido'
                    Severity = $state[$key].Severity; Code = $parts[1]; Title = $parts[2]; Detail = '' } |
                    Export-Csv $alertsCsv -NoTypeInformation -Append -Encoding UTF8
                $state.Remove($key)
                $resolvedCount++
            }
        }
        $results += [pscustomobject]@{ Computer = $name; Group = $ep.Group; Status = 'OK'
            Score = $report.Score; Grade = $report.Grade
            Critico = $report.FindingCounts.Critico; Alto = $report.FindingCounts.Alto; Medio = $report.FindingCounts.Medio
            NewAlerts = $newCount; Resolved = $resolvedCount
            CollectedAt = $report.CollectedAt; Snapshot = $snapshot; Error = '' }
    }
    $stateTmp = $statePath + '.tmp'
    ConvertTo-Json -InputObject $state -Depth 4 | Set-Content -LiteralPath $stateTmp -Encoding UTF8
    Move-Item -LiteralPath $stateTmp -Destination $statePath -Force
    $results | Export-Csv (Join-Path $DataRoot 'Reports\latest-status.csv') -NoTypeInformation -Encoding UTF8
    ConvertTo-Json -InputObject @($results) -Depth 5 |
        Set-Content (Join-Path $DataRoot 'Reports\latest-status.json') -Encoding UTF8
    return @($results)
}

function Test-NZIntegrity {
    # Confere os arquivos do pacote contra o MANIFEST.sha256 (detecta arquivo alterado/corrompido).
    param([string]$Root = (Get-NZRootPath))
    $manifest = Join-Path $Root 'MANIFEST.sha256'
    if (-not (Test-Path -LiteralPath $manifest)) { throw 'MANIFEST.sha256 não encontrado nesta pasta.' }
    $results = @()
    foreach ($line in (Get-Content -LiteralPath $manifest)) {
        if ($line -notmatch '^([0-9a-fA-F]{64})\s+\*?(.+)$') { continue }
        $expected = $Matches[1].ToLowerInvariant()
        $relative = $Matches[2].Trim()
        $full = Join-Path $Root ($relative -replace '/', '\')
        if (-not (Test-Path -LiteralPath $full)) {
            $results += [pscustomobject]@{ File = $relative; Status = 'Ausente' }
        } else {
            $actual = (Get-FileHash -LiteralPath $full -Algorithm SHA256).Hash.ToLowerInvariant()
            $results += [pscustomobject]@{ File = $relative
                Status = if ($actual -eq $expected) { 'OK' } else { 'ALTERADO' } }
        }
    }
    return @($results)
}

# ---------- Clonagem: impressão digital, referência e comparação ----------
function Get-NZLocalFingerprint {
    $agent = Join-Path $PSScriptRoot '..\Agent\NZCA-Agent.ps1'
    if (-not (Test-Path -LiteralPath $agent)) { throw "Agente não encontrado: $agent" }
    $raw = & $agent -Mode Fingerprint
    return ($raw | ConvertFrom-Json)
}

function Save-NZFingerprint {
    param([Parameter(Mandatory)]$Fingerprint, [string]$ClientName = '',
          [string]$Directory = (Join-Path (Get-NZRootPath) 'Reports\Impressoes-Digitais'))
    New-Item -ItemType Directory -Path $Directory -Force | Out-Null
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $safePc = ($Fingerprint.ComputerName -replace '[^\w\-]', '_')
    $prefix = if ($ClientName) { (($ClientName -replace '[^\w\-]', '_') + '-') } else { '' }
    $path = Join-Path $Directory ("{0}{1}-impressao-{2}.json" -f $prefix, $safePc, $stamp)
    $Fingerprint | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $path -Encoding UTF8
    return $path
}

function Read-NZFingerprint {
    param([Parameter(Mandatory)][string]$Path)
    $obj = Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
    if ($obj.Schema -ne 'NZCA-FP-1.0' -or -not $obj.Identifiers) {
        throw "Este arquivo não é uma impressão digital do NZ CYBER AUDIT: $Path"
    }
    return $obj
}

$script:NZIdLabels = [ordered]@{
    DiskSerial = 'Série física do disco'; DiskGuid = 'GUID do disco (GPT)'
    VolumeGuid = 'GUID do volume do Windows'; VolumeSerial = 'Serial do volume'
    PartitionGuids = 'GUIDs das partições'; MachineGuid = 'MachineGuid do Windows'
    MachineSid = 'SID da máquina'; SusClientId = 'ID do Windows Update'
    SqMachineId = 'ID de telemetria (SQM)'; ProductId = 'ProductId do Windows'
    SystemUuid = 'UUID do equipamento'; BaseboardSerial = 'Serial da placa-mãe'
    BiosSerial = 'Serial do BIOS/equipamento'; TpmEkHash = 'Chave do TPM (hash)'
    MacAddresses = 'Endereços MAC físicos'; InstallDate = 'Data de instalação do Windows'
}

function Compare-NZFingerprints {
    # Referência x atual do MESMO computador: o que mudou desde que a referência foi guardada?
    param([Parameter(Mandatory)]$Baseline, [Parameter(Mandatory)]$Current)
    $weights = @{ DiskSerial = 40; DiskGuid = 20; VolumeGuid = 20; VolumeSerial = 15
        PartitionGuids = 10; MachineGuid = 20; MachineSid = 25; SusClientId = 5
        SqMachineId = 5; ProductId = 5; SystemUuid = 25; BaseboardSerial = 20
        BiosSerial = 15; TpmEkHash = 20; MacAddresses = 10; InstallDate = 15 }
    $rows = @(); $score = 0; $changed = @()
    foreach ($key in $script:NZIdLabels.Keys) {
        $b = $Baseline.Identifiers.$key; $c = $Current.Identifiers.$key
        $result = 'Sem dados'
        if ($b -and $c -and $b.Present -and $c.Present) {
            if ($b.Hash -eq $c.Hash) { $result = 'Igual' }
            else { $result = 'MUDOU'; $score += $weights[$key]; $changed += $key }
        }
        $rows += [pscustomobject]@{ Identifier = $script:NZIdLabels[$key]; Key = $key
            Baseline = if ($b) { $b.Masked } else { '' }
            Current = if ($c) { $c.Masked } else { '' }
            Result = $result; Weight = $weights[$key] }
    }
    $score = [math]::Min(100, $score)
    $patterns = @()
    $diskChanged = $changed -contains 'DiskSerial'
    $identityKept = -not ($changed -contains 'MachineGuid') -and -not ($changed -contains 'VolumeGuid')
    $hardwareChanged = @($changed | Where-Object { $_ -in @('SystemUuid','BaseboardSerial','TpmEkHash','MacAddresses') }).Count -ge 2
    if ($diskChanged -and $identityKept) {
        $patterns += 'PADRÃO CLÁSSICO DE CLONAGEM/TROCA DE DISCO: o disco físico é outro, mas a identidade do Windows e do volume foi mantida — típico de imagem clonada ou restaurada para um disco novo.'
    }
    if (-not $diskChanged -and $hardwareChanged -and $identityKept) {
        $patterns += 'DISCO EM OUTRO HARDWARE: disco e Windows são os mesmos, mas placa/TPM/rede mudaram — o disco foi movido ou clonado para outro equipamento.'
    }
    if (($changed -contains 'MachineGuid') -and ($changed -contains 'MachineSid') -and -not $diskChanged) {
        $patterns += 'IDENTIDADE NOVA NO MESMO DISCO: Windows reinstalado ou generalizado (sysprep) no mesmo disco.'
    }
    if ($changed.Count -ge 10) {
        $patterns += 'QUASE TUDO MUDOU: provavelmente é outro computador ou uma reinstalação completa, não o mesmo sistema.'
    }
    $verdict = if ($score -ge 60) { 'MUITO FORTE: conjunto de identificadores mudou' }
        elseif ($score -ge 30) { 'FORTE INDÍCIO de disco/sistema substituído ou clonado' }
        elseif ($score -ge 10) { 'ATENÇÃO: mudança isolada, pode ser manutenção legítima' }
        else { 'SEM SINAIS de troca ou clonagem desde a referência' }
    [pscustomobject]@{ Mode = 'Baseline'; Score = $score; Verdict = $verdict
        BaselineComputer = $Baseline.ComputerName; BaselineDate = $Baseline.CollectedAt
        CurrentComputer = $Current.ComputerName; CurrentDate = $Current.CollectedAt
        Changed = $changed; Patterns = $patterns; Rows = $rows }
}

function Compare-NZClonePair {
    # Dois computadores: eles compartilham a mesma identidade de Windows?
    # Identidade igual + hardware diferente = imagem clonada sem sysprep.
    param([Parameter(Mandatory)]$A, [Parameter(Mandatory)]$B)
    $sharedWeights = @{ MachineGuid = 35; MachineSid = 35; SusClientId = 20
        VolumeSerial = 20; VolumeGuid = 25; DiskGuid = 25; PartitionGuids = 15
        SqMachineId = 10; ProductId = 5; InstallDate = 5 }
    $hardwareKeys = @('DiskSerial','SystemUuid','BaseboardSerial','BiosSerial','TpmEkHash','MacAddresses')
    $rows = @(); $sharedScore = 0; $shared = @(); $hardwareDiff = @(); $hardwareSame = @()
    foreach ($key in $script:NZIdLabels.Keys) {
        $entryA = $A.Identifiers.$key; $entryB = $B.Identifiers.$key
        $result = 'Sem dados'
        if ($entryA -and $entryB -and $entryA.Present -and $entryB.Present) {
            if ($entryA.Hash -eq $entryB.Hash) {
                $result = 'IGUAL nos dois'
                if ($sharedWeights.ContainsKey($key)) { $sharedScore += $sharedWeights[$key]; $shared += $key }
                if ($key -in $hardwareKeys) { $hardwareSame += $key }
            } else {
                $result = 'Diferente'
                if ($key -in $hardwareKeys) { $hardwareDiff += $key }
            }
        }
        $rows += [pscustomobject]@{ Identifier = $script:NZIdLabels[$key]; Key = $key
            Baseline = if ($entryA) { $entryA.Masked } else { '' }
            Current = if ($entryB) { $entryB.Masked } else { '' }
            Result = $result; Weight = if ($sharedWeights.ContainsKey($key)) { $sharedWeights[$key] } else { 0 } }
    }
    $sharedScore = [math]::Min(100, $sharedScore)
    $patterns = @()
    if ($hardwareSame.Count -ge 3 -and $sharedScore -ge 50) {
        $patterns += 'Hardware e identidade iguais: provavelmente é o mesmo computador (ou a mesma referência coletada duas vezes).'
    } elseif ($sharedScore -ge 50 -and $hardwareDiff.Count -ge 2) {
        $patterns += 'PADRÃO DE IMAGEM CLONADA SEM SYSPREP: os dois compartilham a identidade do Windows/volume, mas o hardware é diferente.'
    } elseif ($sharedScore -ge 25) {
        $patterns += 'Identidade parcialmente compartilhada: investigue a origem da instalação dos dois.'
    }
    $verdict = if ($hardwareSame.Count -ge 3 -and $sharedScore -ge 50) { 'MESMO COMPUTADOR (ou mesma referência)' }
        elseif ($sharedScore -ge 50 -and $hardwareDiff.Count -ge 2) { 'FORTE INDÍCIO de imagem clonada entre os dois PCs' }
        elseif ($sharedScore -ge 25) { 'ATENÇÃO: identidade compartilhada parcialmente' }
        else { 'SEM SINAIS de clonagem entre os dois PCs' }
    [pscustomobject]@{ Mode = 'Pair'; Score = $sharedScore; Verdict = $verdict
        BaselineComputer = $A.ComputerName; BaselineDate = $A.CollectedAt
        CurrentComputer = $B.ComputerName; CurrentDate = $B.CollectedAt
        Changed = $shared; Patterns = $patterns; Rows = $rows }
}

function Export-NZCloneComparison {
    param([Parameter(Mandatory)]$Comparison,
          [string]$Directory = (Join-Path (Get-NZRootPath) 'Reports'))
    New-Item -ItemType Directory -Path $Directory -Force | Out-Null
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $path = Join-Path $Directory "NZCA-Clonagem-$stamp.txt"
    $lines = New-Object System.Collections.ArrayList
    [void]$lines.Add('NZ CYBER AUDIT 5.3 PRO - VERIFICAÇÃO DE CLONAGEM')
    [void]$lines.Add(('Comparação: {0} ({1})  x  {2} ({3})' -f $Comparison.BaselineComputer,
        $Comparison.BaselineDate, $Comparison.CurrentComputer, $Comparison.CurrentDate))
    [void]$lines.Add(('VEREDITO: {0}  (pontuação {1}/100)' -f $Comparison.Verdict, $Comparison.Score))
    foreach ($p in $Comparison.Patterns) { [void]$lines.Add(''); [void]$lines.Add($p) }
    [void]$lines.Add('')
    [void]$lines.Add('EVIDÊNCIAS (valores mascarados; comparação feita por hash SHA-256):')
    foreach ($r in $Comparison.Rows) {
        [void]$lines.Add((' - {0}: {1} -> {2}  [{3}]' -f $r.Identifier, $r.Baseline, $r.Current, $r.Result))
    }
    [void]$lines.Add('')
    [void]$lines.Add('Causas legítimas possíveis: troca de disco/placa em manutenção, restauração de backup,')
    [void]$lines.Add('reinstalação do Windows, imagem corporativa preparada com sysprep. Este método mostra')
    [void]$lines.Add('indícios fortes e rastreáveis; prova jurídica exige perícia forense com imagem do disco.')
    ($lines -join "`r`n") | Set-Content -LiteralPath $path -Encoding UTF8
    return $path
}

# ---------- Central de Correções (corrigir com confirmação) ----------
# Regras: nada é aplicado sem clique e confirmação; antes de corrigir, tenta
# criar ponto de restauração; tudo fica registrado em Reports\Correcoes-*.txt.
# Correções perigosas ou irreversíveis viram "guiadas" (abrem a tela certa).
function Get-NZFixCatalog {
    [ordered]@{
        EnableDefender = @{ Title = 'Reativar proteção do antivírus (tempo real + comportamento)'; Type = 'Automática'; Risk = 'Segura'; Reboot = $false
            Codes = @('NO_ANTIVIRUS','REALTIME_OFF','BEHAVIOR_MONITOR_OFF')
            Description = 'Liga a proteção em tempo real e o monitoramento de comportamento do Microsoft Defender.' }
        UpdateSignatures = @{ Title = 'Atualizar assinaturas do antivírus agora'; Type = 'Automática'; Risk = 'Segura'; Reboot = $false
            Codes = @('SIGNATURES_OLD','SIGNATURES_AGING')
            Description = 'Baixa a inteligência de segurança mais recente do Defender.' }
        QuickScan = @{ Title = 'Fazer verificação rápida do antivírus'; Type = 'Automática'; Risk = 'Segura'; Reboot = $false
            Codes = @('NO_RECENT_SCAN')
            Description = 'Inicia a varredura rápida do Defender (pode levar alguns minutos).' }
        FullScan = @{ Title = 'Fazer verificação completa do antivírus'; Type = 'Automática'; Risk = 'Cautela'; Reboot = $false
            Codes = @('DEFENDER_DETECTIONS','STARTUP_FROM_TEMP','SUSPICIOUS_TASK','SERVICE_FROM_TEMP','PROCESS_FROM_TEMP')
            Description = 'Varredura completa do Defender. Pode levar bastante tempo e deixar o PC lento durante o processo.' }
        EnableFirewall = @{ Title = 'Ligar o Firewall do Windows (todos os perfis)'; Type = 'Automática'; Risk = 'Segura'; Reboot = $false
            Codes = @('FIREWALL_OFF')
            Description = 'Ativa os perfis Domínio, Privado e Público do firewall.' }
        EnableWindowsUpdate = @{ Title = 'Reativar o Windows Update e procurar atualizações'; Type = 'Automática'; Risk = 'Segura'; Reboot = $false
            Codes = @('WINDOWS_UPDATE_DISABLED','UPDATES_OLD','UPDATES_VERY_OLD')
            Description = 'Coloca o serviço em Manual, inicia e dispara a procura por atualizações.' }
        EnableUac = @{ Title = 'Reativar o Controle de Conta de Usuário (UAC)'; Type = 'Automática'; Risk = 'Cautela'; Reboot = $true
            Codes = @('UAC_OFF')
            Description = 'Volta a pedir confirmação para privilégio de administrador. Vale após reiniciar.' }
        DisableSmb1 = @{ Title = 'Desativar o protocolo SMBv1 (antigo e perigoso)'; Type = 'Automática'; Risk = 'Cautela'; Reboot = $true
            Codes = @('SMB1_ENABLED')
            Description = 'Desliga o SMBv1 no servidor de arquivos. Equipamento muito antigo pode depender dele.' }
        EnableRdpNla = @{ Title = 'Exigir NLA na Área de Trabalho Remota'; Type = 'Automática'; Risk = 'Segura'; Reboot = $false
            Codes = @('RDP_NLA_OFF')
            Description = 'Autenticação antes da tela de logon remoto.' }
        DisableRdp = @{ Title = 'Desativar a Área de Trabalho Remota (RDP)'; Type = 'Automática'; Risk = 'Cautela'; Reboot = $false
            Codes = @('RDP_ENABLED')
            Description = 'Fecha o acesso remoto RDP. Quem usa para trabalhar remotamente perde o acesso.' }
        DisableWinRm = @{ Title = 'Parar e desativar o WinRM (gerenciamento remoto)'; Type = 'Automática'; Risk = 'Cautela'; Reboot = $false
            Codes = @('WINRM_RUNNING')
            Description = 'Impede auditoria remota e monitoramento deste PC até ser reativado.' }
        DisableGuest = @{ Title = 'Desativar conta de convidado'; Type = 'Automática'; Risk = 'Segura'; Reboot = $false
            Codes = @('GUEST_ENABLED')
            Description = 'Desativa a conta Guest/Convidado localizada.' }
        AccountLockout = @{ Title = 'Bloquear conta após 5 senhas erradas (15 min)'; Type = 'Automática'; Risk = 'Cautela'; Reboot = $false
            Codes = @('MANY_FAILED_LOGONS','FAILED_LOGONS')
            Description = 'Política local de bloqueio contra adivinhação de senha.' }
        EnableLsa = @{ Title = 'Ativar proteção LSA (RunAsPPL)'; Type = 'Automática'; Risk = 'Cautela'; Reboot = $true
            Codes = @('LSA_PROTECTION_OFF')
            Description = 'Protege credenciais na memória. Vale após reiniciar.' }
        RestartSoon = @{ Title = 'Reiniciar em 2 minutos (concluir atualizações)'; Type = 'Automática'; Risk = 'Cautela'; Reboot = $true
            Codes = @('PENDING_REBOOT','LONG_UPTIME')
            Description = 'Agenda reinicialização em 120 s. Salve o trabalho antes. Para cancelar: shutdown /a' }
        GuideSecurity = @{ Title = 'Abrir Segurança do Windows (proteção contra adulteração)'; Type = 'Guiada'; Risk = 'Manual'; Reboot = $false
            Codes = @('TAMPER_PROTECTION_OFF')
            Description = 'A proteção contra adulteração só pode ser ligada na tela do Windows, por segurança.' }
        GuideStorage = @{ Title = 'Abrir limpeza de disco / armazenamento'; Type = 'Guiada'; Risk = 'Manual'; Reboot = $false
            Codes = @('DISK_ALMOST_FULL','DISK_LOW_SPACE')
            Description = 'Você escolhe o que apagar; o sistema não apaga arquivos sozinho.' }
        GuideBitLocker = @{ Title = 'Abrir criptografia do dispositivo (BitLocker)'; Type = 'Guiada'; Risk = 'Manual'; Reboot = $false
            Codes = @('BITLOCKER_OFF')
            Description = 'Ativar criptografia exige guardar a chave de recuperação: decisão assistida.' }
        GuideDeviceSecurity = @{ Title = 'Abrir segurança do dispositivo (Secure Boot/TPM)'; Type = 'Guiada'; Risk = 'Manual'; Reboot = $false
            Codes = @('SECURE_BOOT_OFF','TPM_ABSENT','TPM_NOT_READY')
            Description = 'Secure Boot e TPM são ajustados na UEFI/BIOS e na tela do Windows.' }
        GuideApps = @{ Title = 'Abrir programas instalados (revisar acesso remoto)'; Type = 'Guiada'; Risk = 'Manual'; Reboot = $false
            Codes = @('REMOTE_TOOL_INSTALLED','CLONE_TOOL_PRESENT')
            Description = 'Desinstalar é decisão sua/cliente; o sistema abre a tela certa.' }
        GuideShares = @{ Title = 'Abrir pastas compartilhadas'; Type = 'Guiada'; Risk = 'Manual'; Reboot = $false
            Codes = @('SMB_SHARE')
            Description = 'Revise permissões das pastas compartilhadas.' }
        GuideUsers = @{ Title = 'Abrir usuários locais'; Type = 'Guiada'; Risk = 'Manual'; Reboot = $false
            Codes = @('MANY_ADMINS','NO_PASSWORD_REQUIRED','OLD_PASSWORD','ACCOUNTS_CREATED')
            Description = 'Senhas e administradores são decisão assistida.' }
        GuideActivation = @{ Title = 'Abrir ativação do Windows'; Type = 'Guiada'; Risk = 'Manual'; Reboot = $false
            Codes = @('WINDOWS_NOT_ACTIVATED')
            Description = 'Confira licença e ativação.' }
        GuideCerts = @{ Title = 'Abrir certificados do computador'; Type = 'Guiada'; Risk = 'Manual'; Reboot = $false
            Codes = @('CERT_EXPIRED')
            Description = 'Renovação de certificado é com a certificadora/contabilidade.' }
        GuideFirewall = @{ Title = 'Abrir Firewall do Windows (portas expostas)'; Type = 'Guiada'; Risk = 'Manual'; Reboot = $false
            Codes = @('RISKY_LISTENING_PORT','PUBLIC_NETWORK_PROFILE')
            Description = 'Bloquear porta/serviço é decisão assistida para não quebrar o trabalho.' }
        GuideClone = @{ Title = 'Revisar clonagem/sysprep na aba Clonagem'; Type = 'Guiada'; Risk = 'Manual'; Reboot = $false
            Codes = @('SYSPREP_INCOMPLETE','EVENT_LOG_CLEARED')
            Description = 'Investigue a origem da instalação e guarde a impressão digital.' }
    }
}

function Get-NZFixPlan {
    param([Parameter(Mandatory)]$Report)
    $catalog = Get-NZFixCatalog
    $plan = @()
    foreach ($action in $catalog.Keys) {
        $def = $catalog[$action]
        $matched = @($Report.Findings | Where-Object { $_.Code -in $def.Codes })
        if ($matched.Count -eq 0) { continue }
        $target = ''
        if ($action -eq 'DisableGuest') {
            $m = [regex]::Match(($matched | Select-Object -First 1).Title, "'([^']+)'")
            if ($m.Success) { $target = $m.Groups[1].Value }
        }
        $plan += [pscustomobject]@{ Action = $action; Title = $def.Title; Type = $def.Type
            Risk = $def.Risk; Reboot = [bool]$def.Reboot; Description = $def.Description
            Findings = @($matched | ForEach-Object { $_.Title }); Target = $target }
    }
    return @($plan)
}

function Invoke-NZFix {
    param([Parameter(Mandatory)][string]$Action, [string]$Target = '')
    $result = [pscustomobject]@{ Action = $Action; Success = $false; Message = ''; RebootRequired = $false }
    try {
        switch ($Action) {
            'EnableDefender' {
                Set-MpPreference -DisableRealtimeMonitoring $false -DisableBehaviorMonitoring $false -ErrorAction Stop
                $result.Message = 'Proteção em tempo real e monitoramento de comportamento reativados.'
            }
            'UpdateSignatures' {
                Update-MpSignature -ErrorAction Stop
                $result.Message = 'Assinaturas atualizadas.'
            }
            'QuickScan' {
                Start-MpScan -ScanType QuickScan -ErrorAction Stop
                $result.Message = 'Verificação rápida concluída.'
            }
            'FullScan' {
                Start-MpScan -ScanType FullScan -ErrorAction Stop
                $result.Message = 'Verificação completa concluída.'
            }
            'EnableFirewall' {
                Set-NetFirewallProfile -Profile Domain, Private, Public -Enabled True -ErrorAction Stop
                $result.Message = 'Firewall ativado em todos os perfis.'
            }
            'EnableWindowsUpdate' {
                Set-Service -Name wuauserv -StartupType Manual -ErrorAction Stop
                Start-Service -Name wuauserv -ErrorAction SilentlyContinue
                try { & "$env:SystemRoot\System32\UsoClient.exe" StartScan } catch { }
                $result.Message = 'Windows Update reativado e procura por atualizações disparada.'
            }
            'EnableUac' {
                Set-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' -Name EnableLUA -Value 1 -ErrorAction Stop
                $result.Message = 'UAC reativado. Reinicie para valer.'
                $result.RebootRequired = $true
            }
            'DisableSmb1' {
                Set-SmbServerConfiguration -EnableSMB1Protocol $false -Force -ErrorAction Stop
                $result.Message = 'SMBv1 desativado no servidor de arquivos. Reinicie quando possível.'
                $result.RebootRequired = $true
            }
            'EnableRdpNla' {
                Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp' -Name UserAuthentication -Value 1 -ErrorAction Stop
                $result.Message = 'NLA exigido no RDP.'
            }
            'DisableRdp' {
                Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server' -Name fDenyTSConnections -Value 1 -ErrorAction Stop
                $result.Message = 'Área de Trabalho Remota desativada.'
            }
            'DisableWinRm' {
                Stop-Service -Name WinRM -Force -ErrorAction Stop
                Set-Service -Name WinRM -StartupType Disabled -ErrorAction Stop
                $result.Message = 'WinRM parado e desativado.'
            }
            'DisableGuest' {
                $name = if ($Target) { $Target } else { 'Guest' }
                Disable-LocalUser -Name $name -ErrorAction Stop
                $result.Message = "Conta '$name' desativada."
            }
            'AccountLockout' {
                & net.exe accounts /lockoutthreshold:5 /lockoutduration:15 /lockoutwindow:15 | Out-Null
                if ($LASTEXITCODE -ne 0) { throw "net accounts retornou código $LASTEXITCODE" }
                $result.Message = 'Bloqueio após 5 tentativas aplicado (15 minutos).'
            }
            'EnableLsa' {
                Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa' -Name RunAsPPL -Value 1 -ErrorAction Stop
                $result.Message = 'Proteção LSA ativada. Reinicie para valer.'
                $result.RebootRequired = $true
            }
            'RestartSoon' {
                & shutdown.exe /r /t 120 /c 'NZ CYBER AUDIT: reiniciando para concluir atualizacoes. Cancele com shutdown /a'
                $result.Message = 'Reinicialização agendada em 120 segundos. Para cancelar: shutdown /a'
                $result.RebootRequired = $true
            }
            'GuideSecurity' { Start-Process 'windowsdefender:'; $result.Message = 'Segurança do Windows aberta.' }
            'GuideStorage' { Start-Process 'ms-settings:storagesense'; $result.Message = 'Armazenamento aberto.' }
            'GuideBitLocker' { Start-Process 'ms-settings:deviceencryption'; $result.Message = 'Criptografia do dispositivo aberta.' }
            'GuideDeviceSecurity' { Start-Process 'windowsdefender:'; $result.Message = 'Segurança do Windows aberta (Segurança do dispositivo).' }
            'GuideApps' { Start-Process 'appwiz.cpl'; $result.Message = 'Programas instalados aberto.' }
            'GuideShares' { Start-Process 'fsmgmt.msc'; $result.Message = 'Pastas compartilhadas aberto.' }
            'GuideUsers' { Start-Process 'lusrmgr.msc'; $result.Message = 'Usuários locais aberto.' }
            'GuideActivation' { Start-Process 'ms-settings:activation'; $result.Message = 'Ativação aberta.' }
            'GuideCerts' { Start-Process 'certlm.msc'; $result.Message = 'Certificados do computador aberto.' }
            'GuideFirewall' { Start-Process 'firewall.cpl'; $result.Message = 'Firewall aberto.' }
            'GuideClone' { $result.Message = 'Use a aba Clonagem: colete a impressão digital e compare com a referência.' }
            default { throw "Correção desconhecida: $Action" }
        }
        $result.Success = $true
    } catch {
        $result.Message = $_.Exception.Message
    }
    return $result
}

function Invoke-NZFixPlan {
    param([Parameter(Mandatory)]$Plan, [bool]$CreateRestorePoint = $true,
          [string]$Directory = (Join-Path (Get-NZRootPath) 'Reports'))
    New-Item -ItemType Directory -Path $Directory -Force | Out-Null
    $restoreNote = 'Ponto de restauração não solicitado.'
    if ($CreateRestorePoint) {
        try {
            Enable-ComputerRestore -Drive $env:SystemDrive -ErrorAction Stop
            Checkpoint-Computer -Description 'NZ CYBER AUDIT - antes das correcoes' -RestorePointType MODIFY_SETTINGS -ErrorAction Stop
            $restoreNote = 'Ponto de restauração criado antes das correções.'
        } catch {
            $restoreNote = "Não foi possível criar ponto de restauração: $($_.Exception.Message)"
        }
    }
    $results = @()
    foreach ($item in @($Plan)) {
        $r = Invoke-NZFix -Action $item.Action -Target $item.Target
        $results += [pscustomobject]@{ Action = $item.Action; Title = $item.Title
            Success = $r.Success; Message = $r.Message; RebootRequired = $r.RebootRequired }
    }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $logPath = Join-Path $Directory "Correcoes-$stamp.txt"
    $lines = @('NZ CYBER AUDIT 5.3 PRO - REGISTRO DE CORREÇÕES',
        ('Data: {0}  Computador: {1}  Usuário: {2}' -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'), $env:COMPUTERNAME, $env:USERNAME),
        $restoreNote, '')
    foreach ($r in $results) {
        $lines += ('[{0}] {1} - {2}{3}' -f $(if ($r.Success) { 'OK' } else { 'FALHA' }), $r.Title, $r.Message,
            $(if ($r.RebootRequired) { ' (reiniciar necessário)' } else { '' }))
    }
    ($lines -join "`r`n") | Set-Content -LiteralPath $logPath -Encoding UTF8
    [pscustomobject]@{ Results = $results; RestoreNote = $restoreNote; LogPath = $logPath }
}

# ---------- Autorreparo do próprio sistema ----------
function Test-NZSelfHealth {
    param([string]$RootPath = (Get-NZRootPath))
    $checks = New-Object System.Collections.ArrayList
    $add = { param($Name, $Status, $Detail, $Fix)
        [void]$checks.Add([pscustomobject]@{ Name = $Name; Status = $Status; Detail = $Detail; Fix = $Fix }) }
    foreach ($dir in @('Reports', 'Data', 'Data\Alertas', 'Central\config')) {
        $full = Join-Path $RootPath $dir
        if (Test-Path -LiteralPath $full) { & $add "Pasta $dir" 'OK' 'Existe.' '' }
        else { & $add "Pasta $dir" 'Problema' 'Pasta ausente.' 'CreateFolders' }
    }
    $configPath = Join-Path $RootPath 'Central\config\endpoints.json'
    if (-not (Test-Path -LiteralPath $configPath)) {
        & $add 'Cadastro de clientes' 'Problema' 'Arquivo de cadastro ausente.' 'RepairConfig'
    } else {
        try {
            $cfg = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
            & $add 'Cadastro de clientes' 'OK' ("{0} computador(es) cadastrado(s)." -f @($cfg.endpoints).Count) ''
        } catch {
            & $add 'Cadastro de clientes' 'Problema' 'Arquivo de cadastro corrompido.' 'RepairConfig'
        }
    }
    try {
        $integrity = @(Test-NZIntegrity -Root $RootPath)
        $badFiles = @($integrity | Where-Object { $_.Status -ne 'OK' })
        if ($badFiles.Count -eq 0) { & $add 'Integridade dos arquivos' 'OK' ("{0} arquivos conferidos." -f $integrity.Count) '' }
        else { & $add 'Integridade dos arquivos' 'Problema' ('Alterados/ausentes: ' + (($badFiles | ForEach-Object { $_.File }) -join ', ') + '. Baixe o pacote original novamente.') '' }
    } catch { & $add 'Integridade dos arquivos' 'Info' 'Manifesto não localizado.' '' }
    $reportsDir = Join-Path $RootPath 'Reports'
    try {
        $probe = Join-Path $reportsDir '.nz-teste-escrita.tmp'
        'ok' | Set-Content -LiteralPath $probe -Encoding UTF8 -ErrorAction Stop
        Remove-Item -LiteralPath $probe -Force
        & $add 'Gravação de relatórios' 'OK' 'Pasta Reports gravável.' ''
    } catch { & $add 'Gravação de relatórios' 'Problema' 'Sem permissão de gravação em Reports.' 'CreateFolders' }
    if ($PSVersionTable.PSVersion.Major -ge 5) {
        & $add 'PowerShell' 'OK' ("Versão {0}." -f $PSVersionTable.PSVersion) ''
    } else { & $add 'PowerShell' 'Problema' ("Versão antiga: {0}." -f $PSVersionTable.PSVersion) '' }
    if ($env:OS -eq 'Windows_NT') {
        foreach ($svc in @(@('WinDefend','Antivírus (Defender)','StartDefender'),
                           @('wuauserv','Windows Update','StartWindowsUpdate'),
                           @('WinRM','Gerenciamento remoto (WinRM)','StartWinRm'))) {
            $service = Get-Service -Name $svc[0] -ErrorAction SilentlyContinue
            if (-not $service) { & $add $svc[1] 'Info' 'Serviço não localizado.' '' }
            elseif ($service.Status -eq 'Running') { & $add $svc[1] 'OK' 'Em execução.' '' }
            elseif ($svc[0] -eq 'WinRM') { & $add $svc[1] 'Info' 'Parado (normal se não usa auditoria remota).' $svc[2] }
            else { & $add $svc[1] 'Problema' 'Serviço parado.' $svc[2] }
        }
        $agentTask = Get-ScheduledTask -TaskName 'NZ-CYBER-AUDIT-Agent' -ErrorAction SilentlyContinue
        if ($agentTask) { & $add 'Agente de coleta' 'OK' 'Tarefa agendada instalada.' '' }
        else { & $add 'Agente de coleta' 'Info' 'Não instalado neste PC (opcional).' 'InstallAgent' }
        $monitorTask = Get-ScheduledTask -TaskName 'NZ-CYBER-AUDIT-Monitor' -ErrorAction SilentlyContinue
        if ($monitorTask) { & $add 'Monitoramento automático' 'OK' 'Tarefa agendada instalada.' '' }
        else { & $add 'Monitoramento automático' 'Info' 'Desligado (opcional).' 'InstallMonitor' }
    }
    return @($checks)
}

function Invoke-NZSelfRepair {
    param([Parameter(Mandatory)]$Checks, [string]$RootPath = (Get-NZRootPath))
    $results = @()
    $fixes = @($Checks | Where-Object { $_.Fix } | ForEach-Object { $_.Fix } | Select-Object -Unique)
    foreach ($fix in $fixes) {
        $ok = $false; $message = ''
        try {
            switch ($fix) {
                'CreateFolders' {
                    foreach ($dir in @('Reports', 'Data', 'Data\Alertas', 'Central\config')) {
                        New-Item -ItemType Directory -Path (Join-Path $RootPath $dir) -Force | Out-Null
                    }
                    $message = 'Pastas do sistema recriadas.'
                }
                'RepairConfig' {
                    $configPath = Join-Path $RootPath 'Central\config\endpoints.json'
                    New-Item -ItemType Directory -Path (Split-Path $configPath) -Force | Out-Null
                    if (Test-Path -LiteralPath $configPath) {
                        $backup = "$configPath.corrompido-$(Get-Date -Format 'yyyyMMdd-HHmmss').bak"
                        Copy-Item -LiteralPath $configPath -Destination $backup -Force
                        $message = "Cadastro corrompido guardado em $backup e recriado com este computador."
                    } else { $message = 'Cadastro recriado com este computador.' }
                    $default = [pscustomobject]@{ schema = 'NZCA-5.3'; intervalMinutes = 15; timeoutSeconds = 180
                        endpoints = @([pscustomobject]@{ name = 'localhost'; group = 'Este computador'; enabled = $true; notes = '' }) }
                    ($default | ConvertTo-Json -Depth 5) | Set-Content -LiteralPath $configPath -Encoding UTF8
                }
                'StartDefender' {
                    Set-Service -Name WinDefend -StartupType Automatic -ErrorAction Stop
                    Start-Service -Name WinDefend -ErrorAction Stop
                    $message = 'Serviço do Defender iniciado.'
                }
                'StartWindowsUpdate' {
                    Set-Service -Name wuauserv -StartupType Manual -ErrorAction Stop
                    Start-Service -Name wuauserv -ErrorAction SilentlyContinue
                    $message = 'Serviço do Windows Update reativado.'
                }
                'StartWinRm' {
                    Set-Service -Name WinRM -StartupType Automatic -ErrorAction Stop
                    Start-Service -Name WinRM -ErrorAction Stop
                    $message = 'WinRM iniciado (auditoria remota volta a responder).'
                }
                'InstallAgent' {
                    $agent = Join-Path $RootPath 'Agent\NZCA-Agent.ps1'
                    & $agent -Mode Install
                    $message = 'Agente de coleta instalado/reparado.'
                }
                'InstallMonitor' {
                    $installer = Join-Path $RootPath 'Central\Install-MonitorTask.ps1'
                    & $installer
                    $message = 'Monitoramento automático instalado/reparado.'
                }
                default { throw "Reparo desconhecido: $fix" }
            }
            $ok = $true
        } catch { $message = $_.Exception.Message }
        $results += [pscustomobject]@{ Fix = $fix; Success = $ok; Message = $message }
    }
    return @($results)
}

# ---------- Malware Detector (5.3) ----------
$script:NZMalwarePath = Join-Path $PSScriptRoot 'NZCA-Malware.ps1'
if (Test-Path -LiteralPath $script:NZMalwarePath) { . $script:NZMalwarePath }
$script:NZNetMalwarePath = Join-Path $PSScriptRoot 'NZCA-NetMalware.ps1'
if (Test-Path -LiteralPath $script:NZNetMalwarePath) { . $script:NZNetMalwarePath }

$script:NZClientReportPath = Join-Path $PSScriptRoot 'NZCA-ClientReport.ps1'
if (Test-Path -LiteralPath $script:NZClientReportPath) { . $script:NZClientReportPath }
