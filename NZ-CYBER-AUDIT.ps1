# NZ CYBER AUDIT 5.3 PRO - painel gráfico
# Windows 10/11, Windows PowerShell 5.1. Abra pelo arquivo ABRIR-NZ-CYBER-AUDIT.bat
# (dois cliques) ou execute este script. Como Administrador, a verificação e completa.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$script:Root = $PSScriptRoot
$script:CorePath = Join-Path $PSScriptRoot 'Auditor\NZCA-Core.ps1'
$script:ReportsDir = Join-Path $PSScriptRoot 'Reports'
. $script:CorePath

$script:IsAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$script:LastReport = $null
$script:LastFiles = @()
$script:Bg = $null
$script:ReportPaths = @()

# ---------- cores e fontes ----------
$C = @{
    Bg = [Drawing.Color]::FromArgb(7, 17, 31); Panel = [Drawing.Color]::FromArgb(13, 29, 49)
    Panel2 = [Drawing.Color]::FromArgb(18, 42, 68); Accent = [Drawing.Color]::FromArgb(0, 200, 255)
    AccentDark = [Drawing.Color]::FromArgb(0, 115, 170); Green = [Drawing.Color]::FromArgb(46, 204, 113)
    Text = [Drawing.Color]::FromArgb(229, 238, 248); Muted = [Drawing.Color]::FromArgb(157, 180, 200)
    Warn = [Drawing.Color]::FromArgb(255, 209, 102); Danger = [Drawing.Color]::FromArgb(255, 77, 109)
}
$F = @{
    Title = New-Object Drawing.Font('Segoe UI', 24, [Drawing.FontStyle]::Bold)
    Sub = New-Object Drawing.Font('Segoe UI', 10)
    H = New-Object Drawing.Font('Segoe UI', 13, [Drawing.FontStyle]::Bold)
    Body = New-Object Drawing.Font('Segoe UI', 10.5)
    Small = New-Object Drawing.Font('Segoe UI', 9.5)
    BigBtn = New-Object Drawing.Font('Segoe UI', 13, [Drawing.FontStyle]::Bold)
    Btn = New-Object Drawing.Font('Segoe UI', 10.5, [Drawing.FontStyle]::Bold)
    CardBig = New-Object Drawing.Font('Segoe UI', 30, [Drawing.FontStyle]::Bold)
}

function New-Label($Parent, $Text, $X, $Y, $W, $H = 24, $Font = $null, $Color = $null) {
    $l = New-Object Windows.Forms.Label
    $l.Text = $Text; $l.Location = New-Object Drawing.Point($X, $Y); $l.Size = New-Object Drawing.Size($W, $H)
    $l.Font = if ($Font) { $Font } else { $F.Body }
    $l.ForeColor = if ($Color) { $Color } else { $C.Text }
    $l.BackColor = [Drawing.Color]::Transparent
    $Parent.Controls.Add($l); return $l
}
function New-Button($Parent, $Text, $X, $Y, $W, $H = 44, $Handler = $null, $Primary = $false) {
    $b = New-Object Windows.Forms.Button
    $b.Text = $Text; $b.Location = New-Object Drawing.Point($X, $Y); $b.Size = New-Object Drawing.Size($W, $H)
    $b.FlatStyle = 'Flat'; $b.FlatAppearance.BorderColor = $C.Accent; $b.FlatAppearance.BorderSize = 1
    $b.BackColor = if ($Primary) { $C.AccentDark } else { $C.Panel2 }
    $b.ForeColor = [Drawing.Color]::White
    $b.Font = if ($H -ge 56) { $F.BigBtn } else { $F.Btn }
    $b.Cursor = [Windows.Forms.Cursors]::Hand
    $b.FlatAppearance.MouseOverBackColor = [Drawing.Color]::FromArgb(0, 140, 200)
    $b.FlatAppearance.MouseDownBackColor = [Drawing.Color]::FromArgb(0, 90, 140)
    if ($Handler) { $b.Add_Click($Handler) }
    $Parent.Controls.Add($b); return $b
}
function New-TextBox($Parent, $X, $Y, $W, $Text = '') {
    $t = New-Object Windows.Forms.TextBox
    $t.Location = New-Object Drawing.Point($X, $Y); $t.Size = New-Object Drawing.Size($W, 30)
    $t.Font = $F.Body; $t.Text = $Text
    $t.BackColor = $C.Panel; $t.ForeColor = $C.Text; $t.BorderStyle = 'FixedSingle'
    $Parent.Controls.Add($t); return $t
}
function New-Combo($Parent, $X, $Y, $W, $Items) {
    $cb = New-Object Windows.Forms.ComboBox
    $cb.Location = New-Object Drawing.Point($X, $Y); $cb.Size = New-Object Drawing.Size($W, 30)
    $cb.Font = $F.Body; $cb.DropDownStyle = 'DropDownList'
    $cb.BackColor = $C.Panel; $cb.ForeColor = $C.Text
    foreach ($i in $Items) { [void]$cb.Items.Add($i) }
    if ($cb.Items.Count -gt 0) { $cb.SelectedIndex = 0 }
    $Parent.Controls.Add($cb); return $cb
}
function New-Grid($Parent, $X, $Y, $W, $H, $Columns) {
    $g = New-Object Windows.Forms.DataGridView
    $g.Location = New-Object Drawing.Point($X, $Y); $g.Size = New-Object Drawing.Size($W, $H)
    $g.Anchor = 'Top,Left,Bottom,Right'
    $g.BackgroundColor = $C.Panel; $g.BorderStyle = 'FixedSingle'
    $g.DefaultCellStyle.BackColor = $C.Panel; $g.DefaultCellStyle.ForeColor = $C.Text
    $g.DefaultCellStyle.Font = $F.Small; $g.DefaultCellStyle.SelectionBackColor = $C.AccentDark
    $g.ColumnHeadersDefaultCellStyle.BackColor = $C.Panel2
    $g.ColumnHeadersDefaultCellStyle.ForeColor = $C.Accent
    $g.ColumnHeadersDefaultCellStyle.Font = $F.Btn
    $g.EnableHeadersVisualStyles = $false
    $g.AllowUserToAddRows = $false; $g.AllowUserToDeleteRows = $false
    $g.ReadOnly = $true; $g.RowHeadersVisible = $false
    $g.SelectionMode = 'FullRowSelect'; $g.AutoSizeRowsMode = 'AllCells'
    $g.ScrollBars = 'Both'; $g.RowTemplate.Height = 24; $g.ColumnHeadersHeight = 28
    $g.DefaultCellStyle.WrapMode = 'True'
    $g.AlternatingRowsDefaultCellStyle.BackColor = [Drawing.Color]::FromArgb(16, 36, 58)
    $g.GridColor = [Drawing.Color]::FromArgb(29, 58, 85); $g.CellBorderStyle = 'SingleHorizontal'
    foreach ($col in $Columns) {
        $c = New-Object Windows.Forms.DataGridViewTextBoxColumn
        $c.HeaderText = $col[0]; $c.Width = $col[1]
        [void]$g.Columns.Add($c)
    }
    $Parent.Controls.Add($g); return $g
}
function New-Card($Parent, $X, $Y, $W, $Title) {
    $p = New-Object Windows.Forms.Panel
    $p.Location = New-Object Drawing.Point($X, $Y); $p.Size = New-Object Drawing.Size($W, 118)
    $p.BackColor = $C.Panel; $p.BorderStyle = 'FixedSingle'
    $Parent.Controls.Add($p)
    $strip = New-Object Windows.Forms.Panel; $strip.Dock = 'Top'; $strip.Height = 3; $strip.BackColor = $C.Accent; $p.Controls.Add($strip)
    New-Label $p $Title 14 10 ($W - 28) 22 $F.Small $C.Muted | Out-Null
    $value = New-Label $p '--' 14 34 ($W - 28) 52 $F.CardBig $C.Accent
    $detail = New-Label $p '' 14 88 ($W - 28) 24 $F.Small $C.Muted
    return @{ Panel = $p; Value = $value; Detail = $detail }
}
function Show-Msg($Text, $Title = 'NZ CYBER AUDIT 5.3 PRO') {
    [Windows.Forms.MessageBox]::Show($Text, $Title, 'OK', 'Information') | Out-Null
}

# ---------- janela principal ----------
$form = New-Object Windows.Forms.Form
$form.Text = 'NZ CYBER AUDIT 5.3 PRO - Segurança para você e seus clientes'
$form.Size = New-Object Drawing.Size(1360, 820)
$form.MinimumSize = New-Object Drawing.Size(1240, 700)
$form.StartPosition = 'CenterScreen'
$form.BackColor = $C.Bg; $form.ForeColor = $C.Text
$form.Font = $F.Body

$header = New-Object Windows.Forms.Panel
$header.Dock = 'Top'; $header.Height = 96; $header.BackColor = $C.Bg
$form.Controls.Add($header)
$headerTitle = New-Label $header 'Início' 24 10 620 44 $F.Title $C.Accent
$headerSub = New-Label $header 'Verifique a segurança deste PC, descubra quem está na rede e gere relatório para o cliente.' 26 58 820 24 $F.Sub $C.Muted
$header.Add_Paint({ param($s, $e)
    $r = $s.ClientRectangle
    if ($r.Width -gt 0 -and $r.Height -gt 0) {
        $br = New-Object Drawing.Drawing2D.LinearGradientBrush($r, [Drawing.Color]::FromArgb(7, 17, 31), [Drawing.Color]::FromArgb(6, 52, 88), 0.0)
        $e.Graphics.FillRectangle($br, $r); $br.Dispose()
        $pen = New-Object Drawing.Pen([Drawing.Color]::FromArgb(0, 200, 255), 2)
        $e.Graphics.DrawLine($pen, 0, $r.Height - 1, $r.Width, $r.Height - 1); $pen.Dispose()
    }
})
$adminLabel = New-Label $header '' 860 16 296 48 $F.Small $C.Warn
$adminLabel.TextAlign = 'TopRight'; $adminLabel.Anchor = 'Top,Right'
if ($script:IsAdmin) {
    $adminLabel.Text = 'Executando como Administrador: verificação completa.'
    $adminLabel.ForeColor = $C.Green
} else {
    $adminLabel.Text = 'Sem privilégio de Administrador: algumas verificações ficam de fora.'
}

$statusBar = New-Object Windows.Forms.Panel
$statusBar.Dock = 'Bottom'; $statusBar.Height = 64; $statusBar.BackColor = $C.Panel
$form.Controls.Add($statusBar)
$statusLabel = New-Label $statusBar 'Pronto.' 16 6 760 52 $F.Small $C.Text
$statusLabel.Anchor = 'Top,Left,Right'
$progress = New-Object Windows.Forms.ProgressBar
$progress.Location = New-Object Drawing.Point(800, 20); $progress.Size = New-Object Drawing.Size(220, 22)
$progress.Anchor = 'Top,Right'; $progress.Visible = $false
$statusBar.Controls.Add($progress)
$cancelBtn = New-Button $statusBar 'Cancelar' 1032 14 110 36 $null $false
$cancelBtn.Anchor = 'Top,Right'; $cancelBtn.Visible = $false

$tabs = New-Object Windows.Forms.TabControl
$tabs.Dock = 'Fill'; $tabs.Font = $F.Btn
$form.Controls.Add($tabs)
$tabs.BringToFront()

function New-Tab($Title) {
    $page = New-Object Windows.Forms.TabPage
    $page.Text = $Title; $page.BackColor = $C.Bg; $page.ForeColor = $C.Text
    $page.Padding = New-Object Windows.Forms.Padding(18); $page.AutoScroll = $true
    $tabs.TabPages.Add($page); return $page
}
$tabHome = New-Tab '  Início  '
$tabAudit = New-Tab '  Verificar este PC  '
$tabMalware = New-Tab '  Malware  '
$tabNetMal = New-Tab '  Malware na rede  '
$tabNetwork = New-Tab '  Rede local  '
$tabRemote = New-Tab '  Outro computador  '
$tabClients = New-Tab '  Clientes  '
$tabClone = New-Tab '  Clonagem  '
$tabFix = New-Tab '  Corrigir  '
$tabReports = New-Tab '  Relatórios  '
$tabHelp = New-Tab '  Ajuda  '

# ---------- navegação lateral (substitui as abas) ----------
try { $tabs.Appearance = 'Buttons'; $tabs.SizeMode = 'Fixed'; $tabs.ItemSize = New-Object Drawing.Size(0, 1); $tabs.Padding = New-Object Drawing.Point(0, 0) } catch { }
$sideBg = [Drawing.Color]::FromArgb(5, 12, 22)
$sidebar = New-Object Windows.Forms.Panel
$sidebar.Dock = 'Left'; $sidebar.Width = 184; $sidebar.BackColor = $sideBg
$form.Controls.Add($sidebar); $sidebar.SendToBack()
$brandNz = New-Label $sidebar 'NZ' 16 14 70 44 (New-Object Drawing.Font('Segoe UI', 26, [Drawing.FontStyle]::Bold)) $C.Accent
New-Label $sidebar 'CYBER AUDIT' 18 58 150 20 (New-Object Drawing.Font('Segoe UI', 10, [Drawing.FontStyle]::Bold)) $C.Text | Out-Null
New-Label $sidebar 'versão 5.3 PRO' 18 78 150 18 $F.Small $C.Muted | Out-Null
$navDefs = @(
    @($tabHome, [string][char]0x2302, 'Início', 'Visão geral e ações rápidas'),
    @($tabAudit, [string][char]0x2714, 'Verificar PC', 'Verifique a segurança deste computador e gere a nota de 0 a 100'),
    @($tabMalware, [string][char]0x2623, 'Malware', 'Detecte processos suspeitos, RATs, keyloggers, persistência e rootkits, com correção'),
    @($tabNetMal, [string][char]0x26A0, 'Malware na rede', 'Procure vírus em outros PCs da rede e corrija ou exclua os arquivos maliciosos'),
    @($tabNetwork, [string][char]0x21C4, 'Rede local', 'Descubra quem está conectado à sua rede'),
    @($tabRemote, [string][char]0x2318, 'Outro computador', 'Audite um computador remoto da rede'),
    @($tabClients, [string][char]0x2630, 'Clientes', 'Cadastro e monitoramento dos computadores dos clientes'),
    @($tabClone, [string][char]0x29C9, 'Clonagem', 'Análise forense de clonagem e cópia de sistema'),
    @($tabFix, [string][char]0x271A, 'Corrigir', 'Central de Correções: aplique melhorias de segurança com confirmação'),
    @($tabReports, [string][char]0x25A4, 'Relatórios', 'Relatórios salvos para abrir, enviar e comparar'),
    @($tabHelp, [string][char]0x24D8, 'Ajuda', 'Como usar o NZ CYBER AUDIT'))
$script:NavItems = @()
$navY = 112
foreach ($nd in $navDefs) {
    $nb = New-Object Windows.Forms.Button
    $nb.Text = ('  {0}   {1}' -f $nd[1], $nd[2]); $nb.Tag = $nd[0]
    $nb.Location = New-Object Drawing.Point(0, $navY); $nb.Size = New-Object Drawing.Size(184, 44)
    $nb.FlatStyle = 'Flat'; $nb.FlatAppearance.BorderSize = 0
    $nb.FlatAppearance.MouseOverBackColor = [Drawing.Color]::FromArgb(14, 34, 56)
    $nb.FlatAppearance.MouseDownBackColor = $C.AccentDark
    $nb.TextAlign = 'MiddleLeft'; $nb.Font = $F.Btn; $nb.BackColor = $sideBg; $nb.ForeColor = $C.Muted
    $nb.Cursor = [Windows.Forms.Cursors]::Hand
    $nb.Add_Click({ param($s, $e) $tabs.SelectedTab = $s.Tag; if ($s.Tag -eq $tabReports) { try { Refresh-Reports } catch { } } })
    $sidebar.Controls.Add($nb)
    $script:NavItems += [pscustomobject]@{ Button = $nb; Tab = $nd[0]; Title = $nd[2]; Sub = $nd[3] }
    $navY += 44
}
$navStatus = New-Label $sidebar '' 14 0 160 40 $F.Small $C.Muted
$navStatus.Anchor = 'Bottom,Left'; $navStatus.Top = 0
$sidebar.Add_Resize({ $navStatus.Top = $sidebar.Height - 52 })
if ($script:IsAdmin) { $navStatus.Text = [string][char]0x25CF + ' Administrador' ; $navStatus.ForeColor = $C.Green }
else { $navStatus.Text = [string][char]0x25CF + ' Sem Administrador (verificação limitada)'; $navStatus.ForeColor = $C.Warn }
function Set-NavActive {
    foreach ($it in $script:NavItems) {
        if ($tabs.SelectedTab -eq $it.Tab) {
            $it.Button.BackColor = $C.AccentDark; $it.Button.ForeColor = [Drawing.Color]::White
            $headerTitle.Text = $it.Title; $headerSub.Text = $it.Sub
        } else { $it.Button.BackColor = $sideBg; $it.Button.ForeColor = $C.Muted }
    }
}
$tabs.Add_SelectedIndexChanged({ Set-NavActive })
Set-NavActive

# ---------- execução em segundo plano (a tela não trava) ----------
$timer = New-Object Windows.Forms.Timer
$timer.Interval = 400

function Set-Busy($Busy, $Text = '') {
    $progress.Visible = $Busy; $cancelBtn.Visible = $Busy
    if ($Busy) { $progress.Style = 'Marquee'; $statusLabel.Text = $Text }
    foreach ($b in $script:ActionButtons) { $b.Enabled = -not $Busy }
}
function Start-Bg($Kind, $ScriptText, $Arguments, $StatusText) {
    if ($script:Bg) { Show-Msg 'Já existe uma tarefa em andamento. Aguarde ou cancele.'; return }
    $ps = [PowerShell]::Create()
    [void]$ps.AddScript($ScriptText)
    foreach ($a in $Arguments) { [void]$ps.AddArgument($a) }
    $script:Bg = @{ PS = $ps; Handle = $ps.BeginInvoke(); Kind = $Kind; Started = Get-Date; Progress = $null }
    Set-Busy $true $StatusText
    $timer.Start()
}
$cancelBtn.Add_Click({
    if ($script:Bg) {
        try { $script:Bg.PS.Stop() } catch { }
        try { $script:Bg.PS.Dispose() } catch { }
        $script:Bg = $null; $timer.Stop(); Set-Busy $false
        $statusLabel.Text = 'Tarefa cancelada.'
    }
})
$timer.Add_Tick({
    if (-not $script:Bg) { $timer.Stop(); return }
    $elapsed = [int]((Get-Date) - $script:Bg.Started).TotalSeconds
    if ($script:Bg.Kind -in @('Scan', 'NmProbe', 'NmScan') -and $script:Bg.Progress -and [int]$script:Bg.Progress.Total -gt 0) {
        $progress.Style = 'Continuous'; $progress.Maximum = [int]$script:Bg.Progress.Total
        $progress.Value = [math]::Min([int]$script:Bg.Progress.Done, $progress.Maximum)
        $statusLabel.Text = ('Procurando dispositivos na rede... {0} de {1} endereços ({2}s)' -f $script:Bg.Progress.Done, $script:Bg.Progress.Total, $elapsed)
    } else {
        $statusLabel.Text = ('Trabalhando... {0}s' -f $elapsed)
    }
    if (-not $script:Bg.Handle.IsCompleted) { return }
    $kind = $script:Bg.Kind
    try {
        $allOut = @($script:Bg.PS.EndInvoke($script:Bg.Handle))
        $result = $allOut | Select-Object -First 1
        if ($kind -in @('MalReport', 'NmProbe', 'NmScan', 'NmFix', 'NmReport')) { $result = $allOut }
        $errors = @($script:Bg.PS.Streams.Error)
        if ($errors.Count -gt 0 -and -not $result) { throw $errors[0].Exception.Message }
        switch ($kind) {
            'LocalAudit' { On-AuditDone $result 'Verificação deste PC concluida.' }
            'RemoteAudit' { On-AuditDone $result 'Auditoria remota concluida.' }
            'Scan' { On-ScanDone $result }
            'TestRemote' { On-TestRemoteDone $result }
            'Cycle' { On-CycleDone $result }
            'Fingerprint' { On-FingerprintDone $result }
            'ApplyFixes' { On-FixesDone $result }
            'SelfHealth' { Show-SelfChecks $result; $statusLabel.Text = 'Verificação do sistema concluída.' }
            'SelfRepair' { On-SelfRepairDone $result }
            'MalScan' { On-MalScanDone $result }
            'MalFix' { On-MalFixDone $result }
            'MalReport' { On-MalReportDone $result }
            'NmProbe' { On-NmProbeDone $result }
            'NmScan' { On-NmScanDone $result }
            'NmFix' { On-NmFixDone $result }
            'NmReport' { On-NmReportDone $result }
        }
    } catch {
        $statusLabel.Text = 'Algo deu errado. Veja a mensagem.'
        Show-Msg ("Não foi possível concluir:`r`n`r`n" + $_.Exception.Message) 'Erro'
    } finally {
        try { $script:Bg.PS.Dispose() } catch { }
        $script:Bg = $null; $timer.Stop(); Set-Busy $false
    }
})

# ---------- aba Início ----------
New-Label $tabHome 'O que você quer fazer?' 24 20 600 32 $F.H $C.Text | Out-Null
$btnHomeAudit = New-Button $tabHome 'VERIFICAR ESTE PC AGORA' 24 64 520 64 $null $true
New-Label $tabHome 'Antivírus, firewall, atualizações, contas, acesso remoto, portas abertas e muito mais. Gera nota de 0 a 100 e relatório pronto.' 24 136 520 48 $F.Small $C.Muted | Out-Null
$btnHomeNetwork = New-Button $tabHome 'QUEM ESTÁ NA MINHA REDE?' 568 64 520 64 $null $false
New-Label $tabHome 'Lista computadores, impressoras e equipamentos ligados na rede local, com alertas de serviços expostos.' 568 136 520 48 $F.Small $C.Muted | Out-Null
$btnHomeRemote = New-Button $tabHome 'AUDITAR OUTRO COMPUTADOR' 24 196 520 56 $null $false
$btnHomeReports = New-Button $tabHome 'VER RELATÓRIOS SALVOS' 568 196 520 56 $null $false
$btnHomeNetwork.Add_Click({ $tabs.SelectedTab = $tabNetwork })
$btnHomeRemote.Add_Click({ $tabs.SelectedTab = $tabRemote })
$btnHomeReports.Add_Click({ Refresh-Reports; $tabs.SelectedTab = $tabReports })

New-Label $tabHome 'Cliente (vai no relatório):' 24 264 300 22 $F.Small $C.Muted | Out-Null
$clientBox = New-TextBox $tabHome 24 288 300 ''
New-Label $tabHome 'Técnico:' 340 264 240 22 $F.Small $C.Muted | Out-Null
$techBox = New-TextBox $tabHome 340 288 240 ''
New-Label $tabHome 'Ordem de serviço:' 596 264 160 22 $F.Small $C.Muted | Out-Null
$osBox = New-TextBox $tabHome 596 288 160 ''
New-Label $tabHome 'Modo de verificação:' 772 264 316 22 $F.Small $C.Muted | Out-Null
$profileCombo = New-Combo $tabHome 772 288 316 @('Rápida (visita ao cliente)', 'Completa (mais precisa)')
$cardScore = New-Card $tabHome 24 338 262 'NOTA DE SEGURANÇA (ÚLTIMA VERIFICAÇÃO)'
$cardFindings = New-Card $tabHome 302 338 262 'PROBLEMAS QUE PEDEM ATENÇÃO'
$cardComputer = New-Card $tabHome 580 338 262 'ESTE COMPUTADOR'
$cardLast = New-Card $tabHome 858 338 262 'ÚLTIMA VERIFICAÇÃO'
$cardMalware = New-Card $tabHome 24 470 262 'RISCO DE MALWARE (ÚLTIMA DETECÇÃO)'
$cardMalware.Value.Font = $F.H; $cardMalware.Value.Text = 'Não verificado'; $cardMalware.Value.ForeColor = $C.Muted
$cardMalware.Detail.Text = 'Clique em Detectar malware'
$btnHomeMalware = New-Button $tabHome 'DETECTAR MALWARE AGORA' 302 470 540 118 $null $true
$btnHomeMalware.Add_Click({ $tabs.SelectedTab = $tabMalware; $btnMalScan.PerformClick() })
$cardComputer.Value.Text = $env:COMPUTERNAME; $cardComputer.Value.Font = $F.H
$cardComputer.Detail.Text = ('Usuário: {0}' -f $env:USERNAME)
$cardLast.Value.Font = $F.H

New-Label $tabHome 'Como funciona, em 3 passos:' 24 472 600 28 $F.H $C.Text | Out-Null
New-Label $tabHome "1. Clique em VERIFICAR ESTE PC AGORA e aguarde alguns segundos.`r`n2. Veja a nota e a lista de problemas, do mais grave para o menos grave, com o que fazer em cada um.`r`n3. Abra o relatório bonito (HTML) para imprimir ou o resumo em texto para enviar ao cliente no WhatsApp/e-mail." 24 502 1080 66 $F.Body $C.Muted | Out-Null
New-Label $tabHome 'Use somente em computadores e redes seus ou com autorização do dono. Esta ferramenta apenas le configurações: não apaga nada, não desliga serviços e não tenta invadir equipamentos.' 24 574 1080 36 $F.Small $C.Warn | Out-Null
if (-not $script:IsAdmin) {
    $btnElevate = New-Button $tabHome 'REABRIR COMO ADMINISTRADOR (recomendado)' 568 574 520 44 {
        try {
            Start-Process powershell.exe -Verb RunAs -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $PSCommandPath + '"'))
            $form.Close()
        } catch { Show-Msg 'Não foi possível reabrir como Administrador. Você pode continuar assim mesmo, com verificação parcial.' }
    } $true
}

# ---------- aba Verificar este PC ----------
New-Label $tabAudit 'Verificação completa deste computador' 24 18 700 30 $F.H $C.Text | Out-Null
$btnAudit = New-Button $tabAudit 'VERIFICAR AGORA' 24 56 300 56 $null $true
$auditSummary = New-Label $tabAudit 'Clique em VERIFICAR AGORA. O resultado aparece aqui, do problema mais grave para o menos grave.' 344 62 760 52 $F.Body $C.Muted
New-Label $tabAudit 'Mostrar:' 24 128 70 26 $F.Body $C.Muted | Out-Null
$filterSeverity = New-Combo $tabAudit 96 124 180 @('Todos', 'Crítico', 'Alto', 'Médio', 'Baixo', 'Info')
New-Label $tabAudit 'Buscar:' 292 128 64 26 $F.Body $C.Muted | Out-Null
$filterText = New-TextBox $tabAudit 358 124 320 ''
$btnOpenHtml = New-Button $tabAudit 'ABRIR RELATÓRIO BONITO' 694 120 220 40 $null $false
$btnOpenSummary = New-Button $tabAudit 'RESUMO P/ CLIENTE' 926 120 190 40 $null $false
$findingsGrid = New-Grid $tabAudit 24 176 1092 420 @(
    @('Gravidade', 96), @('Categoria', 110), @('Problema', 270), @('Detalhe', 310), @('O que fazer', 306))

function Show-Findings {
    $findingsGrid.Rows.Clear()
    if (-not $script:LastReport) { return }
    $sevDisplay = $filterSeverity.SelectedItem
    $sev = switch ($sevDisplay) { 'Crítico' { 'Critico' } 'Médio' { 'Medio' } default { $sevDisplay } }
    $text = $filterText.Text.Trim()
    $colors = @{ Critico = [Drawing.Color]::FromArgb(255, 77, 109); Alto = [Drawing.Color]::FromArgb(255, 140, 66)
        Medio = [Drawing.Color]::FromArgb(255, 209, 102); Baixo = [Drawing.Color]::FromArgb(76, 201, 240)
        Info = [Drawing.Color]::FromArgb(157, 180, 200) }
    foreach ($f in $script:LastReport.Findings) {
        if ($sev -ne 'Todos' -and $f.Severity -ne $sev) { continue }
        if ($text -and (($f.Title + ' ' + $f.Detail + ' ' + $f.Category) -notlike "*$text*")) { continue }
        $sevText = switch ($f.Severity) { 'Critico' { 'Crítico' } 'Medio' { 'Médio' } default { $f.Severity } }
        $idx = $findingsGrid.Rows.Add($sevText, $f.Category, $f.Title, $f.Detail, $f.Recommendation)
        $findingsGrid.Rows[$idx].Cells[0].Style.ForeColor = $colors[$f.Severity]
        $findingsGrid.Rows[$idx].Cells[0].Style.Font = $F.Btn
    }
    if ($findingsGrid.Rows.Count -eq 0) {
        [void]$findingsGrid.Rows.Add('Info', 'Geral', 'Nada para mostrar com esse filtro',
            'Se a verificação já foi feita, não há itens nessa gravidade/busca.', '')
    }
}
$filterSeverity.Add_SelectedIndexChanged({ Show-Findings })
$filterText.Add_TextChanged({ Show-Findings })

function Get-SelectedProfile {
    if ($profileCombo.SelectedItem -like 'Completa*') { return 'Full' } else { return 'Quick' }
}
function Get-ReportMeta {
    @{ ClientName = $clientBox.Text.Trim(); Technician = $techBox.Text.Trim(); ServiceOrder = $osBox.Text.Trim() }
}
$script:AuditScript = @'
param($Core, $Profile, $Meta)
. $Core
$r = Get-NZLocalAudit -Profile $Profile
foreach ($k in $Meta.Keys) { $r | Add-Member -NotePropertyName $k -NotePropertyValue $Meta[$k] -Force }
$files = Export-NZReport $r
[pscustomobject]@{ Report = $r; Files = @($files) }
'@
function Start-LocalAudit {
    $tabs.SelectedTab = $tabAudit
    Start-Bg 'LocalAudit' $script:AuditScript `
        @($script:CorePath, (Get-SelectedProfile), (Get-ReportMeta)) 'Verificando este PC (antivírus, firewall, contas, rede...)...'
}
$btnAudit.Add_Click({ Start-LocalAudit })
$btnHomeAudit.Add_Click({ Start-LocalAudit })

function On-AuditDone($Result, $Message) {
    $script:LastReport = $Result.Report
    $script:LastFiles = @($Result.Files)
    $r = $Result.Report
    $auditSummary.Text = ('{0} - Nota {1}/100 ({2}). {3} crítico(s), {4} alto(s), {5} médio(s), {6} baixo(s), {7} informação(ões). Relatórios salvos na pasta Reports.' -f `
        $r.ComputerName, $r.Score, $r.Grade, $r.FindingCounts.Critico, $r.FindingCounts.Alto,
        $r.FindingCounts.Medio, $r.FindingCounts.Baixo, $r.FindingCounts.Info)
    $cardScore.Value.Text = ('{0}/100' -f $r.Score)
    $cardScore.Value.ForeColor = if ($r.Score -ge 75) { $C.Green } elseif ($r.Score -ge 55) { $C.Warn } else { $C.Danger }
    $cardScore.Detail.Text = ('{0} - {1}' -f $r.ComputerName, $r.Grade)
    $attention = [int]$r.FindingCounts.Critico + [int]$r.FindingCounts.Alto + [int]$r.FindingCounts.Medio
    $cardFindings.Value.Text = [string]$attention
    $cardFindings.Value.ForeColor = if ($attention -eq 0) { $C.Green } elseif ([int]$r.FindingCounts.Critico + [int]$r.FindingCounts.Alto -gt 0) { $C.Danger } else { $C.Warn }
    $cardFindings.Detail.Text = 'críticos + altos + médios'
    $cardLast.Value.Text = ([string]$r.CollectedAt).Substring(0, 16)
    $cardLast.Detail.Text = $r.ComputerName
    Show-Findings
    $statusLabel.Text = $Message
    if ($r.DurationSeconds) {
        $modeText = if ($r.Profile -eq 'Quick') { 'rápida' } else { 'completa' }
        $statusLabel.Text = "$Message Verificação $modeText em $($r.DurationSeconds)s."
    }
    $tabs.SelectedTab = $tabAudit
}
$btnOpenHtml.Add_Click({
    $html = $script:LastFiles | Where-Object { $_ -like '*.html' } | Select-Object -First 1
    if ($html -and (Test-Path $html)) { Start-Process $html }
    else { Show-Msg 'Faça uma verificação primeiro; o relatório e gerado automaticamente.' }
})
$btnOpenSummary.Add_Click({
    $txt = $script:LastFiles | Where-Object { $_ -like '*-resumo.txt' } | Select-Object -First 1
    if ($txt -and (Test-Path $txt)) { Start-Process notepad.exe $txt }
    else { Show-Msg 'Faça uma verificação primeiro; o resumo e gerado automaticamente.' }
})

# ---------- aba Rede local ----------
New-Label $tabNetwork 'Quem esta ligado na rede local?' 24 18 700 30 $F.H $C.Text | Out-Null
New-Label $tabNetwork 'Rede (CIDR):' 24 62 110 28 $F.Body $C.Muted | Out-Null
$cidrBox = New-TextBox $tabNetwork 138 58 210 '192.168.1.0/24'
$btnDetect = New-Button $tabNetwork 'DETECTAR MINHA REDE' 360 54 230 40 {
    $cidr = Get-NZLocalNetworkCidr
    if ($cidr) { $cidrBox.Text = $cidr; $statusLabel.Text = "Rede detectada: $cidr" }
    else { Show-Msg 'Não consegui detectar a rede automaticamente. Confira se o computador esta conectado e informe a rede manualmente (ex.: 192.168.1.0/24).' }
} $false
New-Label $tabNetwork 'Tipo de procura:' 606 62 130 28 $F.Body $C.Muted | Out-Null
$presets = Get-NZPortPresets
$presetCombo = New-Combo $tabNetwork 740 58 250 @($presets.Keys)
$authNetwork = New-Object Windows.Forms.CheckBox
$authNetwork.Text = 'Esta rede e minha ou tenho autorização do dono para verificar.'
$authNetwork.Location = New-Object Drawing.Point(24, 108); $authNetwork.Size = New-Object Drawing.Size(640, 28)
$authNetwork.Font = $F.Body; $authNetwork.ForeColor = $C.Warn; $authNetwork.BackColor = [Drawing.Color]::Transparent
$tabNetwork.Controls.Add($authNetwork)
$btnScan = New-Button $tabNetwork 'PROCURAR DISPOSITIVOS' 24 142 320 52 $null $true
$scanSummary = New-Label $tabNetwork 'A procura testa apenas se o equipamento responde e quais serviços comuns estão acessíveis. Porta aberta não significa invasão nem vulnerabilidade confirmada.' 364 146 750 52 $F.Small $C.Muted
$devicesGrid = New-Grid $tabNetwork 24 210 1092 386 @(
    @('IP', 120), @('Nome', 210), @('MAC', 140), @('Tipo provavel', 200),
    @('Portas abertas', 150), @('Serviços', 190), @('Alertas', 82))
$btnScan.Add_Click({
    if (-not $authNetwork.Checked) {
        Show-Msg 'Marque a confirmacao de autorização antes de procurar dispositivos na rede.'; return
    }
    $ports = $presets[$presetCombo.SelectedItem]
    $progressData = [hashtable]::Synchronized(@{ Done = 0; Total = 0 })
    Start-Bg 'Scan' 'param($Core, $Cidr, $Ports, $Progress) . $Core; $d = Invoke-NZNetworkScan -Cidr $Cidr -Ports $Ports -Progress $Progress; $csv = Export-NZNetworkScan -Devices @($d) -Cidr $Cidr; [pscustomobject]@{ Devices = @($d); Csv = $csv; Cidr = $Cidr }' `
        @($script:CorePath, $cidrBox.Text.Trim(), [int[]]$ports, $progressData) 'Procurando dispositivos na rede...'
    if ($script:Bg) { $script:Bg.Progress = $progressData }
})
function On-ScanDone($Result) {
    $devicesGrid.Rows.Clear()
    $devices = @($Result.Devices | Where-Object { $_ })
    foreach ($d in $devices) {
        $idx = $devicesGrid.Rows.Add($d.IP, $d.HostName, $d.MacAddress, $d.Type, $d.OpenTCPPorts, $d.Services, $d.Alerts)
        if ($d.Alerts) { $devicesGrid.Rows[$idx].Cells[6].Style.ForeColor = $C.Warn }
    }
    $alertCount = @($devices | Where-Object { $_.Alerts }).Count
    $scanSummary.Text = ('Rede {0}: {1} dispositivo(s) respondendo, {2} com alerta. Lista salva em: {3}' -f `
        $Result.Cidr, $devices.Count, $alertCount, $Result.Csv)
    $statusLabel.Text = 'Procura na rede concluida.'
}

# ---------- aba Outro computador ----------
New-Label $tabRemote 'Auditar outro computador da rede (com autorização)' 24 18 900 30 $F.H $C.Text | Out-Null
New-Label $tabRemote 'Nome ou IP do computador:' 24 66 240 28 $F.Body $C.Muted | Out-Null
$remoteBox = New-TextBox $tabRemote 270 62 320 ''
$btnTestRemote = New-Button $tabRemote 'TESTAR CONEXÃO' 606 58 210 44 $null $false
$btnRemoteAudit = New-Button $tabRemote 'AUDITAR ESTE COMPUTADOR' 24 118 360 56 $null $true
$remoteSummary = New-Label $tabRemote 'Requer: agente instalado no outro PC (pasta Agent > INSTALAR-AGENTE.bat como Administrador), WinRM ativo nele e uma conta administradora autorizada. A senha e pedida numa janela segura do Windows e não fica salva.' 24 188 1092 52 $F.Small $C.Muted
New-Label $tabRemote "Passo a passo resumido:`r`n1. No outro computador, copie a pasta Agent e execute INSTALAR-AGENTE.bat como Administrador.`r`n2. Ainda nele, se for rede privada confiável, um administrador pode ativar o gerenciamento remoto com Enable-PSRemoting -Force (nunca em rede pública).`r`n3. Aqui, informe o nome/IP, clique em TESTAR CONEXÃO e depois em AUDITAR ESTE COMPUTADOR.`r`n4. Digite a conta administradora autorizada quando o Windows pedir. O relatório aparece na aba Verificar este PC e fica salvo em Reports." 24 256 1092 130 $F.Body $C.Text | Out-Null
New-Label $tabRemote 'Não habilite WinRM em redes públicas nem use TrustedHosts com *. Em empresa com dominio, siga a política de TI (Kerberos).' 24 400 1092 30 $F.Small $C.Warn | Out-Null

$btnTestRemote.Add_Click({
    $target = $remoteBox.Text.Trim()
    if (-not $target) { Show-Msg 'Informe o nome ou IP do outro computador.'; return }
    Start-Bg 'TestRemote' 'param($Core, $Target) . $Core; Test-NZRemoteConnection -ComputerName $Target' `
        @($script:CorePath, $target) "Testando conexão com $target..."
})
function On-TestRemoteDone($Result) {
    $msg = "Computador: $($Result.ComputerName)`r`nResponde ao ping: $(if ($Result.Ping) { 'sim' } else { 'não' })`r`nGerenciamento remoto (WinRM): $(if ($Result.WinRmResponding) { 'respondendo - pode auditar' } else { 'sem resposta' })"
    if (-not $Result.WinRmResponding -and $Result.WinRmError) { $msg += "`r`n`r`nDetalhe técnico: $($Result.WinRmError)" }
    $remoteSummary.Text = $msg -replace "`r`n", ' | '
    $statusLabel.Text = 'Teste de conexão concluido.'
    Show-Msg $msg 'Teste de conexão'
}
$btnRemoteAudit.Add_Click({
    $target = $remoteBox.Text.Trim()
    if (-not $target) { Show-Msg 'Informe o nome ou IP do outro computador.'; return }
    $cred = Get-Credential -Message "Conta administradora autorizada de $target"
    if (-not $cred) { $statusLabel.Text = 'Auditoria remota cancelada (sem credenciais).'; return }
    $remoteScript = @'
param($Core, $Target, $Cred, $Profile, $Meta)
. $Core
$r = Invoke-NZRemoteAudit -ComputerName $Target -Credential $Cred -Profile $Profile
foreach ($k in $Meta.Keys) { $r | Add-Member -NotePropertyName $k -NotePropertyValue $Meta[$k] -Force }
$files = Export-NZReport $r
[pscustomobject]@{ Report = $r; Files = @($files) }
'@
    Start-Bg 'RemoteAudit' $remoteScript `
        @($script:CorePath, $target, $cred, (Get-SelectedProfile), (Get-ReportMeta)) "Auditando $target via WinRM..."
})

# ---------- aba Clientes (monitoramento de vários computadores) ----------
New-Label $tabClients 'Computadores dos clientes sob monitoramento' 24 18 900 30 $F.H $C.Text | Out-Null
New-Label $tabClients 'Nome ou IP:' 24 60 100 28 $F.Body $C.Muted | Out-Null
$endpointNameBox = New-TextBox $tabClients 128 56 240 ''
New-Label $tabClients 'Cliente / grupo:' 384 60 130 28 $F.Body $C.Muted | Out-Null
$endpointGroupBox = New-TextBox $tabClients 518 56 240 ''
$btnAddEndpoint = New-Button $tabClients 'ADICIONAR' 774 52 160 40 $null $true
$btnRemoveEndpoint = New-Button $tabClients 'REMOVER' 946 52 140 40 $null $false
$endpointsGrid = New-Grid $tabClients 24 104 1092 196 @(
    @('Computador', 320), @('Cliente / grupo', 420), @('Monitorando?', 180), @('Último resultado', 172))
$btnToggleEndpoint = New-Button $tabClients 'ATIVAR / PAUSAR' 24 312 200 42 $null $false
$btnTestEndpoint = New-Button $tabClients 'TESTAR CONEXÃO' 238 312 200 42 $null $false
$btnAuditEndpoint = New-Button $tabClients 'AUDITAR SELECIONADO' 452 312 260 42 $null $false
$btnRunCycle = New-Button $tabClients 'MONITORAR TODOS AGORA' 726 312 360 42 $null $true
$cycleGrid = New-Grid $tabClients 24 366 1092 170 @(
    @('Computador', 220), @('Cliente / grupo', 200), @('Status', 90), @('Nota', 80),
    @('Crít/Alto/Méd', 130), @('Alertas novos', 120), @('Resolvidos', 110), @('Erro / detalhe', 142))
$btnInstallMonitor = New-Button $tabClients 'MONITORAMENTO AUTOMÁTICO (15 min)' 24 548 360 42 {
    $answer = [Windows.Forms.MessageBox]::Show(
        "Instalar o monitoramento automático a cada 15 minutos neste computador?`r`nEle roda enquanto você estiver logado e só registra alertas novos ou resolvidos.",
        'Monitoramento automático', 'YesNo', 'Question')
    if ($answer -eq 'Yes') {
        try {
            $installer = Join-Path $script:Root 'Central\Install-MonitorTask.ps1'
            Start-Process powershell.exe -Verb RunAs -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $installer + '"'))
            $statusLabel.Text = 'Instalando monitoramento automático (confirme na janela do Windows).'
        } catch { Show-Msg 'Não foi possível instalar o monitoramento automático.' }
    }
} $false
$btnUninstallMonitor = New-Button $tabClients 'DESLIGAR AUTOMÁTICO' 398 548 240 42 {
    try {
        $uninstaller = Join-Path $script:Root 'Central\Uninstall-MonitorTask.ps1'
        Start-Process powershell.exe -Verb RunAs -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $uninstaller + '"'))
        $statusLabel.Text = 'Removendo monitoramento automático (confirme na janela do Windows).'
    } catch { Show-Msg 'Não foi possível remover o monitoramento automático.' }
} $false
$btnOpenAlerts = New-Button $tabClients 'VER ALERTAS' 652 548 200 42 {
    $alerts = Join-Path $script:Root 'Data\Alerts\alerts.csv'
    if (Test-Path -LiteralPath $alerts) { Start-Process notepad.exe $alerts }
    else { Show-Msg 'Nenhum alerta registrado ainda. Rode MONITORAR TODOS AGORA.' }
} $false
$btnOpenData = New-Button $tabClients 'ABRIR PASTA DE DADOS' 866 548 220 42 {
    $dataDir = Join-Path $script:Root 'Data'
    New-Item -ItemType Directory -Path $dataDir -Force | Out-Null
    Start-Process explorer.exe $dataDir
} $false

$script:Endpoints = @()
function Refresh-Endpoints {
    try { $script:Endpoints = @(Get-NZEndpoints) } catch { $script:Endpoints = @() }
    $endpointsGrid.Rows.Clear()
    foreach ($ep in $script:Endpoints) {
        [void]$endpointsGrid.Rows.Add($ep.ComputerName, $ep.Group,
            $(if ($ep.Enabled) { 'Sim' } else { 'Pausado' }), '')
    }
    if ($endpointsGrid.Rows.Count -eq 0) {
        [void]$endpointsGrid.Rows.Add('(nenhum cadastrado)', 'Adicione o primeiro computador acima', '', '')
    }
}
function Get-SelectedEndpoint {
    $i = $endpointsGrid.CurrentRow.Index
    if ($i -lt 0 -or $i -ge $script:Endpoints.Count) { return $null }
    return $script:Endpoints[$i]
}
function Save-EndpointsOrWarn {
    try { $script:Endpoints = @(Save-NZEndpoints -Endpoints $script:Endpoints); Refresh-Endpoints; return $true }
    catch { Show-Msg $_.Exception.Message 'Cadastro de clientes'; Refresh-Endpoints; return $false }
}
$btnAddEndpoint.Add_Click({
    $name = $endpointNameBox.Text.Trim()
    if (-not $name) { Show-Msg 'Informe o nome ou IP do computador do cliente.'; return }
    $script:Endpoints += [pscustomobject]@{ ComputerName = $name; Enabled = $true; Group = $endpointGroupBox.Text.Trim() }
    if (Save-EndpointsOrWarn) {
        $endpointNameBox.Clear(); $endpointGroupBox.Clear()
        $statusLabel.Text = "Computador $name cadastrado."
    }
})
$btnRemoveEndpoint.Add_Click({
    $ep = Get-SelectedEndpoint
    if (-not $ep) { Show-Msg 'Selecione um computador na lista.'; return }
    $answer = [Windows.Forms.MessageBox]::Show("Remover $($ep.ComputerName) do monitoramento?",
        'Confirmar remoção', 'YesNo', 'Warning')
    if ($answer -eq 'Yes') {
        $script:Endpoints = @($script:Endpoints | Where-Object { $_.ComputerName -ne $ep.ComputerName })
        if (Save-EndpointsOrWarn) { $statusLabel.Text = "$($ep.ComputerName) removido do monitoramento." }
    }
})
$btnToggleEndpoint.Add_Click({
    $ep = Get-SelectedEndpoint
    if (-not $ep) { Show-Msg 'Selecione um computador na lista.'; return }
    $ep.Enabled = -not $ep.Enabled
    [void](Save-EndpointsOrWarn)
})
$btnTestEndpoint.Add_Click({
    $ep = Get-SelectedEndpoint
    if (-not $ep) { Show-Msg 'Selecione um computador na lista.'; return }
    if ($ep.ComputerName -eq 'localhost' -or $ep.ComputerName -eq $env:COMPUTERNAME) {
        Show-Msg 'Este é o próprio computador; não precisa testar conexão.'; return
    }
    Start-Bg 'TestRemote' 'param($Core, $Target) . $Core; Test-NZRemoteConnection -ComputerName $Target' `
        @($script:CorePath, $ep.ComputerName) "Testando conexão com $($ep.ComputerName)..."
})
$btnAuditEndpoint.Add_Click({
    $ep = Get-SelectedEndpoint
    if (-not $ep) { Show-Msg 'Selecione um computador na lista.'; return }
    if ($ep.Group -and -not $clientBox.Text.Trim()) { $clientBox.Text = $ep.Group }
    if ($ep.ComputerName -eq 'localhost' -or $ep.ComputerName -eq $env:COMPUTERNAME) {
        Start-LocalAudit
    } else {
        $remoteBox.Text = $ep.ComputerName
        $tabs.SelectedTab = $tabRemote
        $btnRemoteAudit.PerformClick()
    }
})
$btnRunCycle.Add_Click({
    $enabled = @($script:Endpoints | Where-Object { $_.Enabled })
    if ($enabled.Count -eq 0) { Show-Msg 'Nenhum computador ativo no monitoramento. Adicione ou ative um na lista.'; return }
    $remote = @($enabled | Where-Object { $_.ComputerName -ne 'localhost' -and $_.ComputerName -ne $env:COMPUTERNAME })
    $cred = $null
    if ($remote.Count -gt 0) {
        $cred = Get-Credential -Message 'Conta administradora autorizada dos computadores dos clientes (Cancelar = usar sua conta atual)'
    }
    $cycleScript = @'
param($Core, $Endpoints, $Cred)
. $Core
Invoke-NZMonitorCycle -Endpoints $Endpoints -Credential $Cred
'@
    Start-Bg 'Cycle' $cycleScript @($script:CorePath, $enabled, $cred) `
        ("Monitorando {0} computador(es) em paralelo..." -f $enabled.Count)
})
function On-CycleDone($Result) {
    $cycleGrid.Rows.Clear()
    $ok = 0; $newAlerts = 0
    foreach ($r in @($Result | Where-Object { $_ })) {
        $counts = if ($r.Status -eq 'OK') { "$($r.Critico)/$($r.Alto)/$($r.Medio)" } else { '' }
        $score = if ($null -ne $r.Score) { "$($r.Score) ($($r.Grade))" } else { '' }
        $idx = $cycleGrid.Rows.Add($r.Computer, $r.Group, $r.Status, $score, $counts,
            $r.NewAlerts, $r.Resolved, $r.Error)
        if ($r.Status -eq 'OK') { $ok++; $newAlerts += [int]$r.NewAlerts }
        else { $cycleGrid.Rows[$idx].Cells[2].Style.ForeColor = $C.Danger }
        if ([int]$r.NewAlerts -gt 0) { $cycleGrid.Rows[$idx].Cells[5].Style.ForeColor = $C.Warn }
    }
    $statusLabel.Text = ("Monitoramento concluído: {0} de {1} computador(es) OK, {2} alerta(s) novo(s)." -f `
        $ok, @($Result).Count, $newAlerts)
    $tabs.SelectedTab = $tabClients
}

# ---------- aba Clonagem (impressão digital do PC) ----------
New-Label $tabClone 'Houve clonagem ou troca de disco neste PC?' 24 12 900 28 $F.H $C.Text | Out-Null
New-Label $tabClone 'Método: impressão digital (série do disco, GUIDs, identidade do Windows, placa, TPM e MACs) comparada com uma referência guardada. Sem referência, nenhum programa prova clonagem sozinho — por isso guarde a referência na entrega/instalação.' 24 42 1092 36 $F.Small $C.Muted | Out-Null
$btnCollectFp = New-Button $tabClone '1. COLETAR IMPRESSÃO DESTE PC' 24 84 340 48 $null $true
$btnSaveFp = New-Button $tabClone '2. SALVAR COMO REFERÊNCIA' 380 84 340 48 $null $false
$btnCompareFp = New-Button $tabClone '3. COMPARAR COM REFERÊNCIA' 736 84 380 48 $null $false
$btnComparePair = New-Button $tabClone 'COMPARAR DOIS PCs (identidade duplicada)' 24 140 520 42 $null $false
$btnSaveCloneReport = New-Button $tabClone 'SALVAR RELATÓRIO DA COMPARAÇÃO' 560 140 420 42 $null $false
$cloneVerdict = New-Label $tabClone 'Colete a impressão digital para começar. Na primeira vez, salve como referência e guarde o arquivo fora do PC do cliente (seu pendrive/nuvem).' 24 190 1092 48 $F.Body $C.Warn
$cloneColumns = @(@('Identificador', 196), @('Referência', 92), @('Atual', 92), @('Resultado', 104), @('Peso', 48))
$cloneGridLeft = New-Grid $tabClone 24 244 540 300 $cloneColumns
$cloneGridRight = New-Grid $tabClone 576 244 540 300 $cloneColumns
foreach ($cg in @($cloneGridLeft, $cloneGridRight)) {
    $cg.AutoSizeRowsMode = 'None'; $cg.RowTemplate.Height = 22
    $cg.DefaultCellStyle.Font = New-Object Drawing.Font('Segoe UI', 9)
}

$script:LastFingerprint = $null
$script:LastCloneComparison = $null
$script:SaveFpAfterCollect = $false

function Add-CloneRows($Rows) {
    # 16 identificadores em duas grades de 8: tudo visivel sem rolar.
    $cloneGridLeft.Rows.Clear(); $cloneGridRight.Rows.Clear()
    $half = [math]::Ceiling(@($Rows).Count / 2)
    for ($i = 0; $i -lt @($Rows).Count; $i++) {
        $r = $Rows[$i]
        $grid = if ($i -lt $half) { $cloneGridLeft } else { $cloneGridRight }
        $idx = $grid.Rows.Add($r.Identifier, $r.Baseline, $r.Current, $r.Result, $r.Weight)
        if ($r.Result -eq 'MUDOU' -or $r.Result -eq 'IGUAL nos dois') {
            $grid.Rows[$idx].Cells[3].Style.ForeColor = $C.Warn
            $grid.Rows[$idx].Cells[3].Style.Font = $F.Btn
        } elseif ($r.Result -eq 'Igual' -or $r.Result -eq 'Coletado') {
            $grid.Rows[$idx].Cells[3].Style.ForeColor = $C.Green
        }
    }
}
function Show-Fingerprint($Fp) {
    $rows = @()
    foreach ($prop in $Fp.Identifiers.PSObject.Properties) {
        $label = $script:NZIdLabels[$prop.Name]
        if (-not $label) { $label = $prop.Name }
        $rows += [pscustomobject]@{ Identifier = $label; Baseline = $prop.Value.Masked; Current = ''
            Result = $(if ($prop.Value.Present) { 'Coletado' } else { 'Não localizado' }); Weight = '' }
    }
    Add-CloneRows $rows
    $cloneVerdict.Text = ("Impressão de {0} coletada em {1}. Hash: {2}. Disco: {3} ({4} GB). Agora salve como referência ou compare com uma referência anterior." -f `
        $Fp.ComputerName, $Fp.CollectedAt, $Fp.FingerprintHash, $Fp.Hardware.DiskModel, $Fp.Hardware.DiskSizeGB)
    $cloneVerdict.ForeColor = $C.Text
}
function Show-CloneComparison($Cmp) {
    $script:LastCloneComparison = $Cmp
    Add-CloneRows @($Cmp.Rows)
    $text = "VEREDITO: $($Cmp.Verdict) (pontuação $($Cmp.Score)/100)."
    foreach ($p in $Cmp.Patterns) { $text += "`r`n$p" }
    $cloneVerdict.Text = $text
    $cloneVerdict.ForeColor = if ($Cmp.Score -ge 30) { $C.Danger } elseif ($Cmp.Score -ge 10) { $C.Warn } else { $C.Green }
    $statusLabel.Text = 'Comparação de clonagem concluída.'
}
function Start-CollectFingerprint {
    Start-Bg 'Fingerprint' 'param($Core) . $Core; Get-NZLocalFingerprint' `
        @($script:CorePath) 'Coletando impressão digital do PC...'
}
$btnCollectFp.Add_Click({ $script:SaveFpAfterCollect = $false; Start-CollectFingerprint })
$btnSaveFp.Add_Click({
    if ($script:LastFingerprint) {
        try {
            $path = Save-NZFingerprint -Fingerprint $script:LastFingerprint -ClientName $clientBox.Text.Trim()
            $statusLabel.Text = "Referência salva: $path"
            Show-Msg "Referência salva em:`r`n$path`r`n`r`nGuarde uma cópia fora deste PC (pendrive/nuvem). É ela que permite provar troca/clonagem depois." 'Referência guardada'
        } catch { Show-Msg $_.Exception.Message 'Erro' }
    } else {
        $script:SaveFpAfterCollect = $true
        Start-CollectFingerprint
    }
})
function Select-FingerprintFile($Title) {
    $dialog = New-Object Windows.Forms.OpenFileDialog
    $dialog.Title = $Title
    $dialog.Filter = 'Impressão digital (*.json)|*.json'
    $initial = Join-Path $script:Root 'Reports\Impressoes-Digitais'
    if (Test-Path -LiteralPath $initial) { $dialog.InitialDirectory = $initial }
    if ($dialog.ShowDialog() -eq 'OK') { return $dialog.FileName }
    return $null
}
$btnCompareFp.Add_Click({
    $file = Select-FingerprintFile 'Escolha a referência guardada deste PC'
    if (-not $file) { return }
    try { $baseline = Read-NZFingerprint -Path $file }
    catch { Show-Msg $_.Exception.Message 'Arquivo inválido'; return }
    if ($script:LastFingerprint) {
        Show-CloneComparison (Compare-NZFingerprints -Baseline $baseline -Current $script:LastFingerprint)
    } else {
        $script:PendingBaseline = $baseline
        Start-CollectFingerprint
    }
})
$btnComparePair.Add_Click({
    $fileA = Select-FingerprintFile 'Impressão digital do PC A'
    if (-not $fileA) { return }
    $fileB = Select-FingerprintFile 'Impressão digital do PC B'
    if (-not $fileB) { return }
    try {
        $a = Read-NZFingerprint -Path $fileA
        $b = Read-NZFingerprint -Path $fileB
        Show-CloneComparison (Compare-NZClonePair -A $a -B $b)
    } catch { Show-Msg $_.Exception.Message 'Arquivo inválido' }
})
$btnSaveCloneReport.Add_Click({
    if (-not $script:LastCloneComparison) {
        Show-Msg 'Faça uma comparação primeiro (com referência ou entre dois PCs).'; return
    }
    try {
        $path = Export-NZCloneComparison -Comparison $script:LastCloneComparison
        $statusLabel.Text = "Relatório de clonagem salvo: $path"
        Start-Process notepad.exe $path
    } catch { Show-Msg $_.Exception.Message 'Erro' }
})
function On-FingerprintDone($Fp) {
    $script:LastFingerprint = $Fp
    $tabs.SelectedTab = $tabClone
    if ($script:PendingBaseline) {
        $baseline = $script:PendingBaseline
        $script:PendingBaseline = $null
        Show-CloneComparison (Compare-NZFingerprints -Baseline $baseline -Current $Fp)
    } else {
        Show-Fingerprint $Fp
    }
    $statusLabel.Text = 'Impressão digital coletada.'
    if ($script:SaveFpAfterCollect) {
        $script:SaveFpAfterCollect = $false
        $btnSaveFp.PerformClick()
    }
}

# ---------- aba Corrigir ----------
New-Label $tabFix 'Central de Correções' 24 12 700 28 $F.H $C.Text | Out-Null
New-Label $tabFix 'O sistema corrige sozinho o que é seguro, depois da sua confirmação e criando ponto de restauração. O que exige decisão (BitLocker, desinstalar programa, apagar arquivo) ele abre a tela certa do Windows. Tudo fica registrado em Reports.' 24 42 1092 36 $F.Small $C.Muted | Out-Null
$btnFixAnalyze = New-Button $tabFix '1. ANALISAR ÚLTIMA VERIFICAÇÃO' 24 84 360 48 $null $true
$btnFixSelected = New-Button $tabFix '2. CORRIGIR SELECIONADA' 400 84 330 48 $null $false
$btnFixSafe = New-Button $tabFix 'CORRIGIR TODAS AS SEGURAS' 746 84 370 48 $null $false
$fixGrid = New-Grid $tabFix 24 142 1092 238 @(
    @('Correção', 430), @('Resolve', 330), @('Tipo', 110), @('Risco', 110), @('Reinicia?', 112))
$script:FixPlan = @()
function Show-FixPlan($Plan) {
    $script:FixPlan = @($Plan)
    $fixGrid.Rows.Clear()
    foreach ($item in $script:FixPlan) {
        $idx = $fixGrid.Rows.Add($item.Title, ($item.Findings -join '; '), $item.Type, $item.Risk,
            $(if ($item.Reboot) { 'Sim' } else { 'Não' }))
        $color = switch ($item.Risk) { 'Segura' { $C.Green } 'Cautela' { $C.Warn } default { $C.Muted } }
        $fixGrid.Rows[$idx].Cells[3].Style.ForeColor = $color
        $fixGrid.Rows[$idx].Cells[3].Style.Font = $F.Btn
    }
    if ($script:FixPlan.Count -eq 0) {
        $fixStatus.Text = 'Nenhuma correção disponível para a última verificação. Rode "Verificar este PC" primeiro ou o PC já está em ordem.'
    } else {
        $safe = @($script:FixPlan | Where-Object { $_.Risk -eq 'Segura' }).Count
        $fixStatus.Text = ("{0} correção(ões) disponível(is), {1} segura(s) para aplicar de uma vez. Selecione uma linha para corrigir individualmente." -f $script:FixPlan.Count, $safe)
    }
}
$fixStatus = New-Label $tabFix 'Clique em "Analisar última verificação" para ver o que dá para corrigir.' 24 388 1092 36 $F.Small $C.Warn
$btnFixAnalyze.Add_Click({
    $report = $script:LastReport
    if (-not $report) {
        $lastJson = Get-NZReportFiles -Directory $script:ReportsDir |
            Where-Object { $_.Extension -eq '.json' -and $_.Name -notlike '*Impressao*' } | Select-Object -First 1
        if ($lastJson) { try { $report = Get-Content -LiteralPath $lastJson.FullName -Raw | ConvertFrom-Json } catch { } }
    }
    if (-not $report) {
        Show-Msg 'Ainda não há verificação salva. Vá em "Verificar este PC", rode a verificação e volte aqui.' 'Central de Correções'
        $tabs.SelectedTab = $tabAudit
        return
    }
    Show-FixPlan (Get-NZFixPlan -Report $report)
})
function Confirm-And-ApplyFixes($Items) {
    $items = @($Items)
    if ($items.Count -eq 0) { Show-Msg 'Nenhuma correção selecionada.' 'Central de Correções'; return }
    if (-not $script:IsAdmin) {
        Show-Msg 'Correções precisam de Administrador. Feche e abra pelo ABRIR-COMO-ADMINISTRADOR.bat.' 'Central de Correções'
        return
    }
    $list = ($items | ForEach-Object { '• ' + $_.Title + $(if ($_.Reboot) { ' (reiniciar depois)' } else { '' }) }) -join "`r`n"
    $answer = [Windows.Forms.MessageBox]::Show(
        "Aplicar estas correções neste computador?`r`n`r`n$list`r`n`r`nAntes, o sistema tenta criar um ponto de restauração e registra tudo em Reports.",
        'Confirmar correções', 'YesNo', 'Question')
    if ($answer -ne 'Yes') { return }
    $planJson = $items | ConvertTo-Json -Depth 5
    Start-Bg 'ApplyFixes' 'param($Core, $PlanJson) . $Core; Invoke-NZFixPlan -Plan @($PlanJson | ConvertFrom-Json | ForEach-Object { $_ })' `
        @($script:CorePath, $planJson) 'Aplicando correções...'
}
$btnFixSelected.Add_Click({
    if ($fixGrid.SelectedRows.Count -eq 0) { Show-Msg 'Selecione uma correção na tabela.' 'Central de Correções'; return }
    Confirm-And-ApplyFixes @($script:FixPlan[$fixGrid.SelectedRows[0].Index])
})
$btnFixSafe.Add_Click({
    Confirm-And-ApplyFixes @($script:FixPlan | Where-Object { $_.Risk -eq 'Segura' -and $_.Type -eq 'Automática' })
})
function On-FixesDone($Result) {
    $lines = @($Result.RestoreNote, '')
    foreach ($r in $Result.Results) {
        $lines += ('[{0}] {1} - {2}' -f $(if ($r.Success) { 'OK' } else { 'FALHA' }), $r.Title, $r.Message)
    }
    $lines += @('', "Registro salvo em: $($Result.LogPath)",
        'Recomendado: rode "Verificar este PC" de novo para confirmar a nota nova.')
    Show-Msg ($lines -join "`r`n") 'Correções aplicadas'
    $statusLabel.Text = 'Correções concluídas. Verifique o PC de novo para confirmar.'
}
New-Label $tabFix 'O próprio sistema está com erro?' 24 432 700 26 $F.H $C.Text | Out-Null
$btnSelfHealth = New-Button $tabFix 'VERIFICAR O PRÓPRIO SISTEMA' 24 464 360 44 $null $false
$btnSelfRepair = New-Button $tabFix 'CORRIGIR PROBLEMAS DO SISTEMA' 400 464 400 44 $null $false
$selfBox = New-TextBox $tabFix 24 518 1092 ''
$selfBox.Multiline = $true
$selfBox.Height = 96; $selfBox.ScrollBars = 'Vertical'
$script:SelfChecks = @()
function Show-SelfChecks($Checks) {
    $script:SelfChecks = @($Checks)
    $lines = foreach ($c in $script:SelfChecks) {
        '[{0}] {1} - {2}{3}' -f $c.Status.ToUpper(), $c.Name, $c.Detail,
            $(if ($c.Fix) { ' (dá para corrigir)' } else { '' })
    }
    $selfBox.Text = ($lines -join "`r`n")
}
$btnSelfHealth.Add_Click({
    Start-Bg 'SelfHealth' 'param($Core) . $Core; Test-NZSelfHealth' @($script:CorePath) 'Verificando o próprio sistema...'
})
$btnSelfRepair.Add_Click({
    if ($script:SelfChecks.Count -eq 0) {
        Show-Msg 'Primeiro clique em "Verificar o próprio sistema".' 'Autorreparo'
        return
    }
    $fixable = @($script:SelfChecks | Where-Object { $_.Fix -and $_.Status -eq 'Problema' })
    if ($fixable.Count -eq 0) {
        Show-Msg 'Nenhum problema corrigível encontrado. Itens marcados como Info são opcionais.' 'Autorreparo'
        return
    }
    $list = ($fixable | ForEach-Object { '• ' + $_.Name + ': ' + $_.Detail }) -join "`r`n"
    $answer = [Windows.Forms.MessageBox]::Show("Corrigir estes problemas do sistema?`r`n`r`n$list",
        'Autorreparo', 'YesNo', 'Question')
    if ($answer -ne 'Yes') { return }
    $checksJson = $script:SelfChecks | ConvertTo-Json -Depth 4
    Start-Bg 'SelfRepair' 'param($Core, $ChecksJson) . $Core; Invoke-NZSelfRepair -Checks @($ChecksJson | ConvertFrom-Json)' `
        @($script:CorePath, $checksJson) 'Corrigindo o sistema...'
})
function On-SelfRepairDone($Result) {
    $lines = foreach ($r in @($Result)) {
        '[{0}] {1}' -f $(if ($r.Success) { 'OK' } else { 'FALHA' }), $r.Message
    }
    Show-Msg (($lines -join "`r`n") + "`r`n`r`nClique em 'Verificar o próprio sistema' para confirmar.") 'Autorreparo'
    Refresh-Endpoints
}

# ---------- aba Malware (Malware Detector) ----------
New-Label $tabMalware 'Malware Detector' 24 12 700 28 $F.H $C.Text | Out-Null
New-Label $tabMalware 'Procura processos suspeitos, RATs, keyloggers, persistência na inicialização, conexões estranhas, alterações no Windows, tarefas agendadas e sinais de rootkit. Classifica por risco e oferece correção: nada é apagado, arquivos vão para quarentena reversível. Não substitui antivírus.' 24 40 1092 44 $F.Small $C.Muted | Out-Null
$btnMalScan = New-Button $tabMalware 'DETECTAR MALWARE' 24 92 260 52 $null $true
$malMode = New-Combo $tabMalware 296 102 230 @('Completa (mais precisa)', 'Rápida')
$malSummary = New-Label $tabMalware 'Clique em DETECTAR MALWARE. Abra como Administrador para a análise completa.' 540 96 576 48 $F.Body $C.Muted
$btnMalFixSel = New-Button $tabMalware 'CORRIGIR SELECIONADAS' 24 152 240 40 $null $false
$btnMalFixSafe = New-Button $tabMalware 'CORRIGIR O QUE É SEGURO' 274 152 240 40 $null $false
$btnMalDelete = New-Button $tabMalware 'EXCLUIR ARQUIVOS' 524 152 200 40 $null $false
$btnMalDelete.BackColor = [Drawing.Color]::FromArgb(150, 30, 50); $btnMalDelete.FlatAppearance.BorderColor = $C.Danger
$btnMalReport = New-Button $tabMalware 'RELATÓRIO TÉCNICO' 734 152 200 40 $null $false
$btnMalQuar = New-Button $tabMalware 'QUARENTENA' 944 152 172 40 $null $false
$btnMalClient = New-Button $tabMalware 'RELATÓRIO PARA O CLIENTE (PDF)' 24 508 300 36 $null $true
$malGrid = New-Grid $tabMalware 24 202 1092 300 @(
    @('Risco', 70), @('Categoria', 110), @('Ameaça / indicador', 230), @('Evidência', 200), @('Local do arquivo', 290), @('Correção disponível', 192))
$malStatus = New-Label $tabMalware 'Selecione linhas (Ctrl/Shift para várias) e clique em CORRIGIR SELECIONADAS. "Seguro" = reversível e de baixo impacto; "Cautela" = leia o aviso antes.' 336 508 780 44 $F.Small $C.Warn
$script:MalScan = $null
$script:MalRows = @()
$script:MalPlan = @()

function Show-MalwareScan($Scan) {
    $script:MalScan = $Scan
    $script:MalPlan = @(Get-NZMalwarePlan -Scan $Scan)
    $script:MalRows = @()
    $malGrid.Rows.Clear()
    $colors = @{ Critico = [Drawing.Color]::FromArgb(255, 77, 109); Alto = [Drawing.Color]::FromArgb(255, 140, 66)
        Medio = [Drawing.Color]::FromArgb(255, 209, 102); Baixo = [Drawing.Color]::FromArgb(76, 201, 240)
        Info = [Drawing.Color]::FromArgb(157, 180, 200) }
    foreach ($t in @($Scan.Threats)) {
        $lvl = switch ($t.Level) { 'Critico' { 'Crítico' } 'Medio' { 'Médio' } default { $t.Level } }
        $fixText = if ($t.Fix) { '{0} [{1}]' -f $t.Fix.Title, $t.Fix.Risk } else { 'Sem correção automática (veja a recomendação)' }
        $loc = Get-NZThreatLocation $t
        $idx = $malGrid.Rows.Add($lvl, $t.Category, $t.Title, $t.Evidence, $loc, $fixText)
        if ($loc) { $malGrid.Rows[$idx].Cells[4].ToolTipText = $loc }
        $malGrid.Rows[$idx].Cells[0].Style.ForeColor = $colors[[string]$t.Level]
        $malGrid.Rows[$idx].Cells[0].Style.Font = $F.Btn
        $malGrid.Rows[$idx].Cells[2].ToolTipText = ($t.Detail + "`r`n`r`nO que fazer: " + $t.Recommendation)
        $script:MalRows += [pscustomobject]@{ Threat = $t; General = $null }
    }
    foreach ($g in @($script:MalPlan | Where-Object { -not $_.ThreatId })) {
        $idx = $malGrid.Rows.Add('Info', $g.Category, $g.Threat, '', '', ('{0} [{1}]' -f $g.Title, $g.Risk))
        $script:MalRows += [pscustomobject]@{ Threat = $null; General = $g }
    }
    $s = $Scan
    $riskColor = switch ($s.RiskLevel) { 'Crítico' { $C.Danger } 'Alto' { $C.Danger } 'Médio' { $C.Warn } 'Baixo' { $C.Warn } default { $C.Green } }
    $malSummary.ForeColor = $riskColor
    $malSummary.Text = ('Risco: {0} ({1}/100). {2} crítico(s), {3} alto(s), {4} médio(s), {5} baixo(s), {6} info. {7}s.' -f `
        $s.RiskLevel, $s.RiskScore, $s.Counts.Critico, $s.Counts.Alto, $s.Counts.Medio, $s.Counts.Baixo, $s.Counts.Info, $s.DurationSeconds)
    if (@($s.Threats).Count -eq 0) {
        [void]$malGrid.Rows.Add('Info', 'Geral', 'Nenhum indicador de malware encontrado', 'Isso não prova que o PC está limpo; mantenha o antivírus atualizado.', '', '')
    }
}
$btnMalScan.Add_Click({
    $profile = if ($malMode.SelectedIndex -eq 0) { 'Full' } else { 'Quick' }
    Start-Bg 'MalScan' 'param($Core, $Profile) . $Core; Invoke-NZMalwareScan -Profile $Profile' @($script:CorePath, $profile) 'Procurando malware... o modo completo pode levar alguns minutos.'
})
function On-MalScanDone($Scan) {
    Show-MalwareScan $Scan
    $cardMalware.Value.Text = [string]$Scan.RiskLevel
    $cardMalware.Value.ForeColor = switch ($Scan.RiskLevel) { 'Crítico' { $C.Danger } 'Alto' { $C.Danger } 'Médio' { $C.Warn } 'Baixo' { $C.Warn } default { $C.Green } }
    $cardMalware.Detail.Text = ('{0}/100 - {1}' -f $Scan.RiskScore, $Scan.CollectedAt.Substring(0, 16))
    $statusLabel.Text = 'Detecção concluída.'
    if (-not $Scan.IsAdmin) { $malStatus.Text = 'Atenção: sem Administrador várias verificações ficam limitadas (veja "Não foi possível verificar" no relatório).' }
    else { $malStatus.Text = 'Selecione linhas (Ctrl/Shift para várias) e clique em CORRIGIR SELECIONADAS. "Seguro" = reversível e de baixo impacto; "Cautela" = leia o aviso antes.' }
}
function Confirm-And-ApplyMalwareFixes($Items) {
    $items = @($Items)
    if ($items.Count -eq 0) { Show-Msg 'Nada para corrigir na seleção.' 'Malware Detector'; return }
    if (-not $script:IsAdmin) { Show-Msg 'Correções precisam de Administrador. Feche e abra pelo ABRIR-COMO-ADMINISTRADOR.bat.' 'Malware Detector'; return }
    $list = ($items | ForEach-Object { '• [' + $_.Risk + '] ' + $_.Title + $(if ($_.Reboot) { ' (reinicia o PC)' } else { '' }) }) -join "`r`n"
    $answer = [Windows.Forms.MessageBox]::Show(
        "Aplicar estas correções?`r`n`r`n$list`r`n`r`nAntes, o sistema tenta criar um ponto de restauração. Arquivos vão para quarentena (reversível, aba Malware > QUARENTENA), valores alterados do registro são guardados e tudo fica registrado em Reports.",
        'Confirmar correções de malware', 'YesNo', 'Warning')
    if ($answer -ne 'Yes') { return }
    $planJson = $items | ConvertTo-Json -Depth 6
    Start-Bg 'MalFix' 'param($Core, $PlanJson) . $Core; Invoke-NZMalwareFixPlan -Plan (ConvertFrom-NZPlanJson $PlanJson)' @($script:CorePath, $planJson) 'Aplicando correções...'
}
$btnMalFixSel.Add_Click({
    if (-not $script:MalScan) { Show-Msg 'Rode DETECTAR MALWARE primeiro.' 'Malware Detector'; return }
    if ($malGrid.SelectedRows.Count -eq 0) { Show-Msg 'Selecione uma ou mais linhas na tabela.' 'Malware Detector'; return }
    $chosen = @()
    foreach ($row in $malGrid.SelectedRows) {
        if ($row.Index -ge $script:MalRows.Count) { continue }
        $m = $script:MalRows[$row.Index]
        if ($m.Threat) { $chosen += @($script:MalPlan | Where-Object { $_.ThreatId -eq $m.Threat.Id }) }
        elseif ($m.General) { $chosen += $m.General }
    }
    if ($chosen.Count -eq 0) { Show-Msg 'As linhas selecionadas não têm correção automática. Leia a recomendação (passe o mouse sobre a ameaça) e siga manualmente.' 'Malware Detector'; return }
    Confirm-And-ApplyMalwareFixes $chosen
})
$btnMalFixSafe.Add_Click({
    if (-not $script:MalScan) { Show-Msg 'Rode DETECTAR MALWARE primeiro.' 'Malware Detector'; return }
    Confirm-And-ApplyMalwareFixes @($script:MalPlan | Where-Object { $_.Risk -eq 'Segura' })
})
$btnMalClient.Add_Click({
    if (-not $script:MalScan) { Show-Msg 'Rode DETECTAR MALWARE primeiro.' 'Relatório para o cliente'; return }
    $item = [pscustomobject]@{ Computer = $script:MalScan.ComputerName; Error = ''; Scan = $script:MalScan }
    Start-Bg 'NmReport' 'param($Core, $Items, $Dir, $Client, $Tech, $Os) . $Core; Export-NZClientReport -Items $Items -Directory $Dir -ClientName $Client -Technician $Tech -ServiceOrder $Os' @($script:CorePath, @($item), $script:ReportsDir, $clientBox.Text.Trim(), $techBox.Text.Trim(), $osBox.Text.Trim()) 'Gerando o relatório para o cliente...'
})
$btnMalDelete.Add_Click({
    if (-not $script:MalScan) { Show-Msg 'Rode DETECTAR MALWARE primeiro.' 'Malware Detector'; return }
    if ($malGrid.SelectedRows.Count -eq 0) { Show-Msg 'Selecione uma ou mais linhas com ameaças.' 'Malware Detector'; return }
    $ids = @()
    foreach ($row in $malGrid.SelectedRows) { if ($row.Index -lt $script:MalRows.Count -and $script:MalRows[$row.Index].Threat) { $ids += $script:MalRows[$row.Index].Threat.Id } }
    $plan = @(Get-NZMalwareDeletePlan -Scan $script:MalScan -OnlyIds $ids)
    if ($plan.Count -eq 0) { Show-Msg 'As linhas selecionadas não têm arquivo para excluir.' 'Malware Detector'; return }
    if (-not $script:IsAdmin) { Show-Msg 'Excluir precisa de Administrador. Abra pelo ABRIR-COMO-ADMINISTRADOR.bat.' 'Malware Detector'; return }
    $list = ($plan | ForEach-Object { '• ' + $_.Title }) -join "`r`n"
    if ([Windows.Forms.MessageBox]::Show("EXCLUIR DEFINITIVAMENTE?`r`n`r`n$list`r`n`r`nOs arquivos serão APAGADOS (não vão para a quarentena). O SHA-256 fica registrado. Prefira CORRIGIR (quarentena) se tiver dúvida.", 'Excluir arquivos', 'YesNo', 'Stop') -ne 'Yes') { return }
    if ([Windows.Forms.MessageBox]::Show('Confirmação final: apagar definitivamente?', 'Excluir arquivos', 'YesNo', 'Stop') -ne 'Yes') { return }
    Start-Bg 'MalFix' 'param($Core, $PlanJson) . $Core; Invoke-NZMalwareFixPlan -Plan (ConvertFrom-NZPlanJson $PlanJson)' @($script:CorePath, ($plan | ConvertTo-Json -Depth 6)) 'Excluindo arquivos maliciosos...'
})
function On-MalFixDone($Result) {
    $lines = @($Result.RestoreNote, '')
    foreach ($r in $Result.Results) { $lines += ('[{0}] {1} - {2}' -f $(if ($r.Success) { 'OK' } else { 'FALHA' }), $r.Title, $r.Message) }
    $lines += @('', "Registro salvo em: $($Result.LogPath)", 'Recomendado: clique em DETECTAR MALWARE de novo para confirmar.')
    Show-Msg ($lines -join "`r`n") 'Correções aplicadas'
    $statusLabel.Text = 'Correções concluídas. Rode a detecção de novo para confirmar.'
}
$btnMalReport.Add_Click({
    if (-not $script:MalScan) { Show-Msg 'Rode DETECTAR MALWARE primeiro.' 'Malware Detector'; return }
    Start-Bg 'MalReport' 'param($Core, $Scan, $Dir, $Client, $Tech, $Os) . $Core; Export-NZMalwareReport -Scan $Scan -Directory $Dir -ClientName $Client -Technician $Tech -ServiceOrder $Os' `
        @($script:CorePath, $script:MalScan, $script:ReportsDir, $clientBox.Text.Trim(), $techBox.Text.Trim(), $osBox.Text.Trim()) 'Gerando relatório HTML e PDF...'
})
function On-MalReportDone($Files) {
    $files = @($Files)
    $pdf = $files | Where-Object { $_ -like '*.pdf' } | Select-Object -First 1
    $html = $files | Where-Object { $_ -like '*.html' } | Select-Object -First 1
    $statusLabel.Text = 'Relatório do Malware Detector salvo na pasta Reports.'
    if ($pdf) { Start-Process $pdf }
    elseif ($html) {
        Show-Msg "O PDF não pôde ser gerado (precisa do Microsoft Edge ou Google Chrome instalado). O relatório HTML foi salvo e vai abrir agora: use Imprimir > Salvar como PDF." 'Relatório'
        Start-Process $html
    }
}
function Show-QuarantineDialog {
    $items = @(Get-NZQuarantineItems)
    $dlg = New-Object Windows.Forms.Form
    $dlg.Text = 'Quarentena do Malware Detector'; $dlg.Size = New-Object Drawing.Size(860, 460)
    $dlg.StartPosition = 'CenterParent'; $dlg.BackColor = $C.Bg; $dlg.ForeColor = $C.Text; $dlg.Font = $F.Body
    $lb = New-Object Windows.Forms.ListBox
    $lb.Location = New-Object Drawing.Point(16, 16); $lb.Size = New-Object Drawing.Size(812, 320)
    $lb.BackColor = $C.Panel; $lb.ForeColor = $C.Text; $lb.BorderStyle = 'FixedSingle'; $lb.Font = $F.Small
    foreach ($i in $items) { [void]$lb.Items.Add(('{0} | {1} | {2}' -f $i.QuarantinedAt, $i.OriginalPath, $i.Reason)) }
    if ($items.Count -eq 0) { [void]$lb.Items.Add('A quarentena está vazia.') }
    $dlg.Controls.Add($lb)
    $r = New-Button $dlg 'RESTAURAR SELECIONADO' 16 350 260 44 $null $false
    $x = New-Button $dlg 'EXCLUIR DEFINITIVAMENTE' 504 350 110 44 $null $false
    $x.Text = 'EXCLUIR'; $x.BackColor = [Drawing.Color]::FromArgb(150, 30, 50); $x.FlatAppearance.BorderColor = $C.Danger
    $x.Add_Click({
        if ($lb.SelectedIndex -lt 0 -or $items.Count -eq 0) { return }
        $it = $items[$lb.SelectedIndex]
        if ([Windows.Forms.MessageBox]::Show("Excluir DEFINITIVAMENTE este item da quarentena?`r`n`r`n$($it.OriginalPath)`r`n`r`nNão poderá ser restaurado.", 'Excluir da quarentena', 'YesNo', 'Stop') -ne 'Yes') { return }
        try { Remove-NZQuarantineItem -Id $it.Id; Show-Msg 'Item excluído definitivamente.' 'Quarentena'; $dlg.Close() }
        catch { Show-Msg ('Não foi possível excluir: ' + $_.Exception.Message) 'Erro' }
    })
    $o = New-Button $dlg 'ABRIR PASTA' 290 350 200 44 { New-Item -ItemType Directory -Path (Get-NZQuarantineDir) -Force | Out-Null; Start-Process explorer.exe (Get-NZQuarantineDir) } $false
    $c = New-Button $dlg 'FECHAR' 628 350 200 44 { $dlg.Close() } $true
    $r.Add_Click({
        if ($lb.SelectedIndex -lt 0 -or $items.Count -eq 0) { return }
        $it = $items[$lb.SelectedIndex]
        $ok = [Windows.Forms.MessageBox]::Show("Restaurar este arquivo para o local original?`r`n`r`n$($it.OriginalPath)`r`n`r`nEle foi movido por parecer suspeito e pode ser perigoso.", 'Restaurar da quarentena', 'YesNo', 'Warning')
        if ($ok -ne 'Yes') { return }
        try { $dest = Restore-NZQuarantineItem -Id $it.Id; Show-Msg "Arquivo restaurado em:`r`n$dest" 'Quarentena'; $dlg.Close() }
        catch { Show-Msg ("Não foi possível restaurar: " + $_.Exception.Message) 'Erro' }
    })
    [void]$dlg.ShowDialog($form)
}
$btnMalQuar.Add_Click({ Show-QuarantineDialog })

# ---------- aba Malware na rede ----------
New-Label $tabNetMal 'Malware na rede' 24 12 700 28 $F.H $C.Text | Out-Null
New-Label $tabNetMal 'Procura sinais de vírus em outros computadores da rede e permite corrigir (quarentena) ou excluir os arquivos maliciosos. A varredura completa roda no próprio PC remoto via WinRM, com uma conta administradora autorizada. Use somente em computadores seus ou com autorização do dono.' 24 40 1092 44 $F.Small $C.Muted | Out-Null
$authNetMal = New-Object Windows.Forms.CheckBox
$authNetMal.Text = 'Estes computadores são meus ou tenho autorização do dono para verificar e corrigir.'
$authNetMal.Location = New-Object Drawing.Point(24, 88); $authNetMal.Size = New-Object Drawing.Size(760, 26)
$authNetMal.Font = $F.Body; $authNetMal.ForeColor = $C.Warn; $authNetMal.BackColor = [Drawing.Color]::Transparent
$tabNetMal.Controls.Add($authNetMal)
New-Label $tabNetMal 'Computadores (nome ou IP, um por linha):' 24 120 420 22 $F.Small $C.Muted | Out-Null
$nmTargets = New-Object Windows.Forms.TextBox
$nmTargets.Multiline = $true; $nmTargets.ScrollBars = 'Vertical'; $nmTargets.Font = $F.Body
$nmTargets.Location = New-Object Drawing.Point(24, 144); $nmTargets.Size = New-Object Drawing.Size(520, 76)
$nmTargets.BackColor = $C.Panel; $nmTargets.ForeColor = $C.Text; $nmTargets.BorderStyle = 'FixedSingle'
$tabNetMal.Controls.Add($nmTargets)
$btnNmFromNet = New-Button $tabNetMal 'USAR OS DISPOSITIVOS DA REDE LOCAL' 556 144 300 36 $null $false
$nmMode = New-Combo $tabNetMal 868 148 248 @('Completa (mais precisa)', 'Rápida')
$nmHint = New-Label $tabNetMal 'Já vem com o nome deste PC. Para a rede toda: rode "Rede local > Procurar dispositivos" e use o botão acima.' 556 186 560 36 $F.Small $C.Muted
$btnNmProbe = New-Button $tabNetMal 'PROCURAR PORTAS DE RAT (SEM SENHA)' 24 232 330 44 $null $false
$btnNmScan = New-Button $tabNetMal 'DETECTAR MALWARE NOS PCs (WinRM)' 366 232 340 44 $null $true
$btnNmFix = New-Button $tabNetMal 'CORRIGIR SELECIONADOS' 718 232 220 44 $null $false
$btnNmDelete = New-Button $tabNetMal 'EXCLUIR ARQUIVOS' 950 232 166 44 $null $false
$btnNmDelete.BackColor = [Drawing.Color]::FromArgb(150, 30, 50); $btnNmDelete.FlatAppearance.BorderColor = $C.Danger
$nmGrid = New-Grid $tabNetMal 24 288 1092 232 @(
    @('Computador', 110), @('Risco', 64), @('Categoria', 100), @('Ameaça / indicador', 210), @('Evidência', 190), @('Local do arquivo', 270), @('Correção', 148))
$btnNmReport = New-Button $tabNetMal 'RELATÓRIO TÉCNICO' 24 528 190 36 $null $false
$btnNmClient = New-Button $tabNetMal 'RELATÓRIO PARA O CLIENTE (PDF)' 224 528 300 36 $null $true
$nmStatus = New-Label $tabNetMal 'CORRIGIR move para quarentena (reversível). EXCLUIR apaga definitivamente (fica o SHA-256 no registro) e pede confirmação extra.' 536 528 580 40 $F.Small $C.Warn
$script:NmRows = @(); $script:NmResults = @(); $script:NmCred = $null; $script:NmProbe = @()

function Get-NmTargets { return @(Convert-NZTargetList $nmTargets.Text) }
$btnNmFromNet.Add_Click({
    $ips = @(); foreach ($r in $devicesGrid.Rows) { if ($r.Cells[0].Value) { $ips += [string]$r.Cells[0].Value } }
    if ($ips.Count -eq 0) { Show-Msg 'Nenhum dispositivo na lista. Vá em "Rede local" e clique em PROCURAR DISPOSITIVOS primeiro.' 'Malware na rede'; return }
    $nmTargets.Text = ($ips -join "`r`n")
})
function Show-NmRows($Rows) {
    # $Rows: lista de @{ Computer; Level; Category; Title; Evidence; Fix; Threat; Scan }
    $script:NmRows = @($Rows)
    $nmGrid.Rows.Clear()
    $colors = @{ Critico = [Drawing.Color]::FromArgb(255, 77, 109); Alto = [Drawing.Color]::FromArgb(255, 140, 66)
        Medio = [Drawing.Color]::FromArgb(255, 209, 102); Baixo = [Drawing.Color]::FromArgb(76, 201, 240); Info = [Drawing.Color]::FromArgb(157, 180, 200) }
    foreach ($r in $script:NmRows) {
        $lvl = switch ($r.Level) { 'Critico' { 'Crítico' } 'Medio' { 'Médio' } default { $r.Level } }
        $fixText = if ($r.Fix) { '{0} [{1}]' -f $r.Fix.Title, $r.Fix.Risk } else { 'Sem correção automática' }
        $loc = if ($r.Threat) { Get-NZThreatLocation $r.Threat } else { '' }
        $i = $nmGrid.Rows.Add($r.Computer, $lvl, $r.Category, $r.Title, $r.Evidence, $loc, $fixText)
        if ($loc) { $nmGrid.Rows[$i].Cells[5].ToolTipText = ('{0}: {1}' -f $r.Computer, $loc) }
        if ($colors.ContainsKey([string]$r.Level)) { $nmGrid.Rows[$i].Cells[1].Style.ForeColor = $colors[[string]$r.Level] }
    }
}
$btnNmProbe.Add_Click({
    if (-not $authNetMal.Checked) { Show-Msg 'Marque a confirmação de autorização.' 'Malware na rede'; return }
    $t = Get-NmTargets
    if ($t.Count -eq 0) { Show-Msg 'Informe os IPs (ou use os dispositivos da rede local).' 'Malware na rede'; return }
    $prog = [hashtable]::Synchronized(@{ Done = 0; Total = 0 })
    Start-Bg 'NmProbe' 'param($Core, $Ips, $Progress) . $Core; Get-NZRatPortProbe -Ips $Ips -Progress $Progress' @($script:CorePath, [string[]]$t, $prog) 'Procurando portas de RAT/backdoor...'
    if ($script:Bg) { $script:Bg.Progress = $prog }
})
function On-NmProbeDone($Result) {
    $rows = @(); foreach ($x in @($Result | Where-Object { $_ })) { $rows += [pscustomobject]@{ Computer = $x.Computer; Level = $x.Level; Category = $x.Category; Title = $x.Title; Evidence = $x.Evidence; Fix = $null; Threat = $null; Scan = $null } }
    Show-NmRows $rows
    $statusLabel.Text = 'Sonda de portas concluída.'
    if ($rows.Count -eq 0) { $nmStatus.Text = 'Nenhuma porta típica de RAT respondeu nos IPs testados. Isso não prova que estão limpos: use DETECTAR MALWARE NOS PCs.' }
    else { $nmStatus.Text = ('{0} computador(es) com portas suspeitas. Audite-os com DETECTAR MALWARE NOS PCs (WinRM).' -f $rows.Count) }
}
$btnNmScan.Add_Click({
    if (-not $authNetMal.Checked) { Show-Msg 'Marque a confirmação de autorização.' 'Malware na rede'; return }
    $t = Get-NmTargets
    if ($t.Count -eq 0) { Show-Msg 'Informe ao menos um computador.' 'Malware na rede'; return }
    $cred = Get-Credential -Message 'Conta administradora autorizada dos computadores (a senha fica só na memória deste programa)'
    if (-not $cred) { return }
    $script:NmCred = $cred
    $profile = if ($nmMode.SelectedIndex -eq 0) { 'Full' } else { 'Quick' }
    $prog = [hashtable]::Synchronized(@{ Done = 0; Total = 0 })
    Start-Bg 'NmScan' 'param($Core, $Computers, $Cred, $Profile, $Progress) . $Core; Invoke-NZNetworkMalwareSweep -Computers $Computers -Credential $Cred -Profile $Profile -Progress $Progress' @($script:CorePath, [string[]]$t, $cred, $profile, $prog) ('Verificando {0} computador(es) pela rede...' -f $t.Count)
    if ($script:Bg) { $script:Bg.Progress = $prog }
})
function On-NmScanDone($Result) {
    $script:NmResults = @($Result | Where-Object { $_ })
    $rows = @(); $errs = @()
    foreach ($r in $script:NmResults) {
        if ($r.Error) { $errs += ('{0}: {1}' -f $r.Computer, $r.Error); $rows += [pscustomobject]@{ Computer = $r.Computer; Level = 'Info'; Category = 'Conexão'; Title = 'Não foi possível verificar este PC'; Evidence = $r.Error; Fix = $null; Threat = $null; Scan = $null }; continue }
        $sc = $r.Scan
        $plan = @(Get-NZMalwarePlan -Scan $sc)
        foreach ($t in @($sc.Threats)) {
            $fix = $null; if ($t.Fix) { $fix = $t.Fix }
            $rows += [pscustomobject]@{ Computer = $r.Computer; Level = [string]$t.Level; Category = $t.Category; Title = $t.Title; Evidence = $t.Evidence; Fix = $fix; Threat = $t; Scan = $sc }
        }
        if (@($sc.Threats | Where-Object { $_.Level -ne 'Info' }).Count -eq 0) { $rows += [pscustomobject]@{ Computer = $r.Computer; Level = 'Info'; Category = 'Geral'; Title = ('Sem indicadores (risco {0})' -f $sc.RiskLevel); Evidence = ''; Fix = $null; Threat = $null; Scan = $sc } }
    }
    Show-NmRows $rows
    $statusLabel.Text = 'Varredura de rede concluída.'
    $okCount = @($script:NmResults | Where-Object { -not $_.Error }).Count
    $nmStatus.Text = ('{0} de {1} computador(es) verificados.{2} Selecione linhas e use CORRIGIR (quarentena) ou EXCLUIR.' -f $okCount, $script:NmResults.Count, $(if ($errs.Count) { ' Falhas: ' + $errs.Count + ' (WinRM desligado, credencial errada ou firewall).' } else { '' }))
}
function Get-NmSelectedByComputer {
    # Agrupa as linhas selecionadas por computador, com as ameaças escolhidas.
    $by = @{}
    foreach ($row in $nmGrid.SelectedRows) {
        if ($row.Index -ge $script:NmRows.Count) { continue }
        $m = $script:NmRows[$row.Index]
        if (-not $m.Threat -or -not $m.Scan) { continue }
        if (-not $by.ContainsKey($m.Computer)) { $by[$m.Computer] = @{ Scan = $m.Scan; Ids = @() } }
        $by[$m.Computer].Ids += $m.Threat.Id
    }
    return $by
}
function Start-NmFix($Delete) {
    if (-not $script:NmCred) { Show-Msg 'Rode DETECTAR MALWARE NOS PCs primeiro (as credenciais ficam só em memória).' 'Malware na rede'; return }
    $by = Get-NmSelectedByComputer
    if ($by.Count -eq 0) { Show-Msg 'Selecione linhas com ameaças encontradas pela varredura (a sonda de portas não tem correção automática).' 'Malware na rede'; return }
    $jobs = @(); $lines = @()
    foreach ($comp in $by.Keys) {
        $sc = $by[$comp].Scan; $ids = $by[$comp].Ids
        if ($Delete) { $plan = @(Get-NZMalwareDeletePlan -Scan $sc -OnlyIds $ids) }
        else { $plan = @(Get-NZMalwarePlan -Scan $sc | Where-Object { $ids -contains $_.ThreatId }) }
        if ($plan.Count -eq 0) { continue }
        $jobs += [pscustomobject]@{ Computer = $comp; Plan = $plan }
        $lines += ('[{0}]' -f $comp); foreach ($p in $plan) { $lines += ('  • [{0}] {1}' -f $p.Risk, $p.Title) }
    }
    if ($jobs.Count -eq 0) { Show-Msg 'As linhas selecionadas não têm arquivo/correção automática. Veja a recomendação e siga manualmente.' 'Malware na rede'; return }
    $msg = if ($Delete) { "EXCLUIR DEFINITIVAMENTE nos computadores abaixo?`r`n`r`n" + ($lines -join "`r`n") + "`r`n`r`nOs arquivos serão APAGADOS (não vão para a quarentena). O SHA-256 fica registrado em cada PC. Só continue se tiver certeza de que são maliciosos." }
    else { "Aplicar estas correções (quarentena reversível)?`r`n`r`n" + ($lines -join "`r`n") + "`r`n`r`nCada PC tenta criar um ponto de restauração antes." }
    $icon = if ($Delete) { 'Stop' } else { 'Warning' }
    if ([Windows.Forms.MessageBox]::Show($msg, 'Confirmar na rede', 'YesNo', $icon) -ne 'Yes') { return }
    if ($Delete -and [Windows.Forms.MessageBox]::Show('Confirmação final: apagar definitivamente os arquivos listados?', 'EXCLUIR ARQUIVOS', 'YesNo', 'Stop') -ne 'Yes') { return }
    Start-Bg 'NmFix' 'param($Core, $Jobs, $Cred) . $Core; foreach ($j in $Jobs) { try { $r = Invoke-NZRemoteMalwareFix -ComputerName $j.Computer -Credential $Cred -Plan $j.Plan; [pscustomobject]@{ Computer = $j.Computer; Error = ""; Result = $r } } catch { [pscustomobject]@{ Computer = $j.Computer; Error = $_.Exception.Message; Result = $null } } }' @($script:CorePath, $jobs, $script:NmCred) 'Aplicando nos computadores remotos...'
}
$btnNmFix.Add_Click({ Start-NmFix $false })
$btnNmDelete.Add_Click({ Start-NmFix $true })
function On-NmFixDone($Result) {
    $lines = @()
    foreach ($r in @($Result | Where-Object { $_ })) {
        $lines += "[$($r.Computer)]"
        if ($r.Error) { $lines += "  FALHA: $($r.Error)"; continue }
        $lines += "  $($r.Result.RestoreNote)"
        foreach ($x in @($r.Result.Results)) { $lines += ('  [{0}] {1} - {2}' -f $(if ($x.Success) { 'OK' } else { 'FALHA' }), $x.Title, $x.Message) }
    }
    Show-Msg (($lines -join "`r`n") + "`r`n`r`nRode DETECTAR MALWARE NOS PCs de novo para confirmar.") 'Resultado na rede'
    $statusLabel.Text = 'Correções na rede concluídas.'
}
$btnNmReport.Add_Click({
    $scans = @($script:NmResults | Where-Object { -not $_.Error -and $_.Scan } | ForEach-Object { $_.Scan })
    if ($scans.Count -eq 0) { Show-Msg 'Rode DETECTAR MALWARE NOS PCs primeiro.' 'Malware na rede'; return }
    Start-Bg 'NmReport' 'param($Core, $Scans, $Dir, $Client, $Tech, $Os) . $Core; foreach ($s in $Scans) { Export-NZMalwareReport -Scan $s -Directory $Dir -ClientName $Client -Technician $Tech -ServiceOrder $Os }' @($script:CorePath, $scans, $script:ReportsDir, $clientBox.Text.Trim(), $techBox.Text.Trim(), $osBox.Text.Trim()) 'Gerando relatórios dos computadores...'
})
$btnNmClient.Add_Click({
    if ($script:NmResults.Count -eq 0) { Show-Msg 'Rode DETECTAR MALWARE NOS PCs primeiro.' 'Relatório para o cliente'; return }
    $probe = @($script:NmRows | Where-Object { -not $_.Scan -and $_.Level -ne 'Info' } | ForEach-Object { [pscustomobject]@{ Computer = $_.Computer; Title = $_.Title } })
    Start-Bg 'NmReport' 'param($Core, $Items, $Dir, $Client, $Tech, $Os, $Probe) . $Core; Export-NZClientReport -Items $Items -Directory $Dir -ClientName $Client -Technician $Tech -ServiceOrder $Os -PortProbe $Probe' @($script:CorePath, $script:NmResults, $script:ReportsDir, $clientBox.Text.Trim(), $techBox.Text.Trim(), $osBox.Text.Trim(), $probe) 'Gerando o relatório para o cliente...'
})
function On-NmReportDone($Files) {
    $statusLabel.Text = 'Relatórios da rede salvos na pasta Reports.'
    Show-Msg ("Relatórios salvos na pasta Reports (HTML e PDF):`r`n`r`n" + ((@($Files) | Where-Object { $_ -like '*.html' }) -join "`r`n")) 'Relatórios'
    try { Start-Process $script:ReportsDir } catch { }
}

# ---------- aba Relatórios ----------
New-Label $tabReports 'Relatórios salvos (pasta Reports)' 24 18 700 30 $F.H $C.Text | Out-Null
$btnRefreshReports = New-Button $tabReports 'ATUALIZAR LISTA' 24 56 200 44 { Refresh-Reports } $false
$btnOpenReportsFolder = New-Button $tabReports 'ABRIR PASTA' 238 56 200 44 {
    New-Item -ItemType Directory -Path $script:ReportsDir -Force | Out-Null
    Start-Process explorer.exe $script:ReportsDir
} $false
$btnCompare = New-Button $tabReports 'COMPARAR ÚLTIMAS 2 AUDITORIAS' 452 56 360 44 $null $true
$btnDeleteReport = New-Button $tabReports 'EXCLUIR SELECIONADO' 826 56 260 44 $null $false
$reportsList = New-Object Windows.Forms.ListBox
$reportsList.Location = New-Object Drawing.Point(24, 116); $reportsList.Size = New-Object Drawing.Size(1092, 300)
$reportsList.Anchor = 'Top,Left,Bottom,Right'
$reportsList.Font = $F.Body; $reportsList.BackColor = $C.Panel; $reportsList.ForeColor = $C.Text
$reportsList.BorderStyle = 'FixedSingle'
$tabReports.Controls.Add($reportsList)
$compareBox = New-Object Windows.Forms.TextBox
$compareBox.Location = New-Object Drawing.Point(24, 428); $compareBox.Size = New-Object Drawing.Size(1092, 168)
$compareBox.Anchor = 'Left,Bottom,Right'
$compareBox.Multiline = $true; $compareBox.ReadOnly = $true; $compareBox.ScrollBars = 'Vertical'
$compareBox.Font = $F.Body; $compareBox.BackColor = $C.Panel; $compareBox.ForeColor = $C.Text
$compareBox.Text = 'Dica: depois de corrigir os problemas, faça uma nova verificação e clique em COMPARAR ÚLTIMAS 2 AUDITORIAS para ver a nota subir e o que foi resolvido. Dois cliques num relatório abrem o arquivo.'
$tabReports.Controls.Add($compareBox)

function Refresh-Reports {
    $reportsList.Items.Clear(); $script:ReportPaths = @()
    foreach ($file in (Get-NZReportFiles -Directory $script:ReportsDir)) {
        [void]$reportsList.Items.Add(('{0}   ({1} KB, {2})' -f $file.Name, [math]::Round($file.Length / 1KB), $file.LastWriteTime.ToString('dd/MM/yyyy HH:mm')))
        $script:ReportPaths += $file.FullName
    }
    if ($reportsList.Items.Count -eq 0) { [void]$reportsList.Items.Add('Nenhum relatório ainda. Faça uma verificação.') }
}
$reportsList.Add_DoubleClick({
    $i = $reportsList.SelectedIndex
    if ($i -ge 0 -and $i -lt $script:ReportPaths.Count) { Start-Process $script:ReportPaths[$i] }
})
$btnDeleteReport.Add_Click({
    $i = $reportsList.SelectedIndex
    if ($i -lt 0 -or $i -ge $script:ReportPaths.Count) { Show-Msg 'Selecione um relatório na lista.'; return }
    $path = $script:ReportPaths[$i]
    $answer = [Windows.Forms.MessageBox]::Show("Excluir este arquivo?`r`n$path", 'Confirmar exclusão', 'YesNo', 'Warning')
    if ($answer -eq 'Yes') { Remove-Item -LiteralPath $path -Force; Refresh-Reports; $statusLabel.Text = 'Relatório excluido.' }
})
$btnCompare.Add_Click({
    $jsons = @(Get-NZReportFiles -Directory $script:ReportsDir | Where-Object { $_.Extension -eq '.json' })
    if ($jsons.Count -lt 2) { Show-Msg 'Sao necessarias pelo menos 2 auditorias salvas para comparar.'; return }
    try {
        $cmp = Compare-NZAudits -OlderJson $jsons[1].FullName -NewerJson $jsons[0].FullName
        $lines = New-Object System.Collections.ArrayList
        [void]$lines.Add(('Comparacao - {0}' -f $cmp.ComputerName))
        [void]$lines.Add(('Antes ({0}): nota {1}/100    Depois ({2}): nota {3}/100    Variacao: {4}' -f `
            $cmp.OlderDate, $cmp.OlderScore, $cmp.NewerDate, $cmp.NewerScore, $(if ($cmp.ScoreDelta -ge 0) { '+' + $cmp.ScoreDelta } else { $cmp.ScoreDelta })))
        [void]$lines.Add('')
        [void]$lines.Add(('RESOLVIDOS ({0}):' -f @($cmp.ResolvedFindings).Count))
        foreach ($f in $cmp.ResolvedFindings) { [void]$lines.Add(('  [ok] [{0}] {1}' -f $f.Severity, $f.Title)) }
        [void]$lines.Add('')
        [void]$lines.Add(('NOVOS ({0}):' -f @($cmp.NewFindings).Count))
        foreach ($f in $cmp.NewFindings) { [void]$lines.Add(('  [!] [{0}] {1}' -f $f.Severity, $f.Title)) }
        $compareBox.Text = ($lines -join "`r`n")
        $statusLabel.Text = 'Comparacao pronta.'
    } catch { Show-Msg ('Não foi possível comparar: ' + $_.Exception.Message) 'Erro' }
})

# ---------- aba Ajuda ----------
New-Label $tabHelp 'Ajuda rápida e atalhos do Windows' 24 18 700 30 $F.H $C.Text | Out-Null
$helpText = New-Object Windows.Forms.RichTextBox
$helpText.Location = New-Object Drawing.Point(24, 56); $helpText.Size = New-Object Drawing.Size(700, 540)
$helpText.Anchor = 'Top,Left,Bottom'
$helpText.ReadOnly = $true; $helpText.Font = $F.Body
$helpText.BackColor = $C.Panel; $helpText.ForeColor = $C.Text; $helpText.BorderStyle = 'FixedSingle'
$helpText.Text = @"
COMO USAR
- Verificar este PC: um clique, nota de 0 a 100 e lista de problemas com o que fazer. Rode como Administrador para a verificação completa.
- Rede local: detecta sua rede, lista quem esta ligado nela e alerta serviços expostos (Telnet, FTP, RDP, VNC).
- Outro computador: auditoria remota autorizada via WinRM, com agente instalado no destino.
- Clonagem: colete a impressão digital do PC, guarde como referência fora dele e compare depois para detectar troca de disco/clonagem; também compara dois PCs em busca de identidade duplicada (imagem sem sysprep).
- Clientes: cadastre os computadores dos clientes, monitore todos de uma vez (em paralelo, sem alerta duplicado) e, se quiser, ligue o monitoramento automático de 15 em 15 minutos.
- Relatórios: HTML bonito para imprimir, resumo em texto para o cliente, CSV e JSON para comparar depois.
- Modo rápido x completo: o rápido pula eventos e certificados para a visita ser ágil; o completo é o mais preciso. O relatório diz o que ficou de fora.

O QUE A NOTA SIGNIFICA
90-100 Excelente | 75-89 Bom | 55-74 Atenção | 35-54 Risco | 0-34 Crítico.
A nota desconta pontos por problema encontrado (critico pesa mais). Ela mede configuração, não garante que o PC esta livre de vírus.

LIMITES HONESTOS
- Não é antivírus, EDR nem perícia forense.
- Programa de acesso remoto instalado ou porta aberta não provam invasão; são itens para confirmar se são intencionais.
- Alguns itens não puderam ser verificados sem privilégio de Administrador ou nesta edição do Windows; o relatório lista quais foram.

PRIVACIDADE
Os relatórios contém nomes de usuários, programas, processos e IPs. Guarde a pasta Reports com controle de acesso e apague o que não precisar mais. O resumo em texto e a versão segura para enviar ao cliente.

AUTORIZACAO
Use apenas em equipamentos e redes seus ou com autorização expressa do dono. Ha um modelo simples em MODELO-AUTORIZACAO.txt.
"@
$tabHelp.Controls.Add($helpText)
New-Label $tabHelp 'Abrir telas do Windows para corrigir:' 748 56 340 28 $F.H $C.Text | Out-Null
$shortcuts = @(
    @('Segurança do Windows (antivírus/firewall)', 'windowsdefender:'),
    @('Windows Update', 'ms-settings:windowsupdate'),
    @('Firewall do Windows', 'firewall.cpl'),
    @('Usuários locais', 'lusrmgr.msc'),
    @('Serviços', 'services.msc'),
    @('Visualizador de Eventos', 'eventvwr.msc'),
    @('Agendador de Tarefas', 'taskschd.msc'),
    @('Programas instalados', 'appwiz.cpl')
)
$y = 92
foreach ($s in $shortcuts) {
    $target = $s[1]
    $btn = New-Button $tabHelp $s[0] 748 $y 368 42 $null $false
    $btn.Tag = $target
    $btn.Add_Click({ param($sender, $e) try { Start-Process $sender.Tag } catch { Show-Msg 'Não foi possível abrir essa tela nesta edição do Windows.' } })
    $y += 52
}

$btnIntegrity = New-Button $tabHelp 'VERIFICAR INTEGRIDADE DOS ARQUIVOS' 748 508 368 42 {
    try {
        $results = Test-NZIntegrity -Root $script:Root
        $bad = @($results | Where-Object { $_.Status -ne 'OK' })
        if ($bad.Count -eq 0) { Show-Msg ("Todos os {0} arquivos conferem com o manifesto SHA-256. O pacote está íntegro." -f @($results).Count) 'Integridade OK' }
        else { Show-Msg ("Arquivos com problema:`r`n" + (($bad | ForEach-Object { "$($_.File): $($_.Status)" }) -join "`r`n")) 'Integridade' }
    } catch { Show-Msg $_.Exception.Message 'Integridade' }
} $true
$btnSelfTest = New-Button $tabHelp 'EXECUTAR AUTOTESTE' 748 558 368 42 {
    $test = Join-Path $script:Root 'Testar-Sistema.ps1'
    Start-Process powershell.exe -ArgumentList @('-NoExit', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $test + '"'))
} $false

# ---------- início ----------
$script:ActionButtons = @($btnHomeAudit, $btnHomeNetwork, $btnHomeRemote, $btnHomeReports,
    $btnAudit, $btnScan, $btnDetect, $btnTestRemote, $btnRemoteAudit, $btnCompare, $btnRunCycle, $btnAddEndpoint, $btnAuditEndpoint, $btnCollectFp, $btnCompareFp, $btnComparePair, $btnFixAnalyze, $btnHomeMalware, $btnNmProbe, $btnNmScan, $btnNmClient, $btnNmFix, $btnNmDelete, $btnNmReport, $btnMalDelete, $btnMalScan, $btnMalClient, $btnMalFixSel, $btnMalFixSafe, $btnMalReport, $btnMalQuar, $btnFixSelected, $btnFixSafe, $btnSelfHealth, $btnSelfRepair)
$detected = Get-NZLocalNetworkCidr
if ($detected) { $cidrBox.Text = $detected }
# Pré-preenche com este computador (nome e IP) para facilitar o primeiro uso.
$script:ThisHost = $env:COMPUTERNAME
$script:ThisIp = ''
try { $script:ThisIp = [string](Get-NetIPConfiguration -ErrorAction Stop | Where-Object { $_.IPv4Address -and $_.IPv4DefaultGateway } | Select-Object -First 1).IPv4Address.IPAddress } catch { }
if ($script:ThisHost) { $nmTargets.Text = $script:ThisHost }
$statusLabel.Text = ('Este computador: {0}{1}{2}' -f $script:ThisHost, $(if ($script:ThisIp) { ' (' + $script:ThisIp + ')' } else { '' }), $(if ($detected) { ' | Rede: ' + $detected } else { '' }))
Refresh-Reports
Refresh-Endpoints
try {
    $lastJson = Get-NZReportFiles -Directory $script:ReportsDir | Where-Object { $_.Extension -eq '.json' } | Select-Object -First 1
    if ($lastJson) {
        $prev = Get-Content -LiteralPath $lastJson.FullName -Raw | ConvertFrom-Json
        if ($prev.Score -ne $null) {
            $cardScore.Value.Text = ('{0}/100' -f $prev.Score)
            $cardScore.Detail.Text = ('{0} - {1}' -f $prev.ComputerName, $prev.Grade)
            $cardLast.Value.Text = ([string]$prev.CollectedAt).Substring(0, [math]::Min(16, ([string]$prev.CollectedAt).Length))
            $cardLast.Detail.Text = $prev.ComputerName
            $attention = [int]$prev.FindingCounts.Critico + [int]$prev.FindingCounts.Alto + [int]$prev.FindingCounts.Medio
            $cardFindings.Value.Text = [string]$attention
            $cardFindings.Detail.Text = 'críticos + altos + médios'
        }
    }
} catch { }
$statusLabel.Text = if ($script:IsAdmin) { 'Pronto. Clique em VERIFICAR ESTE PC AGORA.' } else { 'Pronto (sem Administrador: verificação parcial).' }

[void]$form.ShowDialog()
